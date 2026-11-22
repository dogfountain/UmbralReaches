"""THE OSSUARY'S BONES (replaces the blob-and-tube skulls and bones of world/areas/ossuary/oss_bone_meshes.gd).

Every skull, femur, rib and vertebra of the crypt, the Charnel and the Lower Count is one of these few meshes, set by
the thousand through MultiMeshes (OssKit). So they are modelled once, as signed-distance sculpts (quad_sdf: smooth unions,
carved sockets), meshed with surface nets and collapsed to a few hundred triangles with the form kept: the brow, the
orbits and the nasal cavity as real sockets, the cheekbones and the arch, the teeth row, the jaw, the epiphyses.

  tools/blender/run.sh ossuary_bones.py -- [--preview DIR]

  art/models/ossuary_bones.glb   per piece `<Name>__bone` (near) and `<Name>Far__bone` (far LOD):
      Skull0  with the jaw, whole          Skull1  no jaw, the right temple stove in, the cheek gone
      Femur   shaft, neck, head, condyles  Rib     a flattened arc            Vertebra  body, arch, spine, transverse
Frames are the game's (OssKit's old meshes): +Y up, a skull faces -Z (Blender +Y), a femur lies along Z, the rib arcs in XZ.
Vertex colour: white bone (mat("bone") tints each instance), dark in the sockets, brown in the stove-in break, grime in the creases.
"""
import bpy
import bmesh
import math
import os
import sys
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quad_sdf as Q
from quad_sdf import Field, Ell, RoundCone, Box
import flicker_lib

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "art", "models", "ossuary_bones.glb")
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = args[args.index("--preview") + 1] if "--preview" in args else ""


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def to_blender(P):
    """game (x, y, z) -> Blender (x, -z, y): Godot's import turns it back."""
    return np.stack([P[:, 0], -P[:, 2], P[:, 1]], 1)


def from_blender(P):
    return np.stack([P[:, 0], P[:, 2], -P[:, 1]], 1)


# ------------------------------------------------------------------------------------------ the fields

def skull_field(broken=False, carve=True):
    """The skull's sculpt, a human's: length : width : height about 1 : 0.78 : 0.85 (0.20 x 0.156 x 0.17 m with the teeth), the vault round and
    high, the occiput bulging at the back, the face a third of the length and set under the forehead. carve=False: the solid only
    (every level shrinks onto it and makes its own sockets)."""
    F = Field()
    F.add(Ell((0, 0.088, 0.012), (0.078, 0.072, 0.088)), 0.03)                 # the vault, round and high
    F.add(Ell((0, 0.066, 0.058), (0.064, 0.06, 0.044)), 0.03)                  # the occiput: bulges out and down at the back
    F.add(RoundCone((-0.05, 0.05, 0.084), (0.05, 0.05, 0.084), 0.013, 0.013), 0.014)    # the nuchal ridge
    F.add(Ell((0, 0.112, -0.046), (0.064, 0.046, 0.05)), 0.03)                 # the forehead: narrower than the vault (the temples pinch in)
    F.add(Ell((0, 0.05, -0.064), (0.056, 0.05, 0.038)), 0.025)                 # the face block, under the forehead
    F.add(RoundCone((-0.04, 0.09, -0.094), (0.04, 0.09, -0.094), 0.0135, 0.0135), 0.012)   # the brow ridge, over both orbits
    F.add(Ell((0, 0.046, -0.104), (0.012, 0.022, 0.012)), 0.012)               # the bridge of the nose
    F.add(Ell((0, 0.024, -0.082), (0.044, 0.034, 0.03)), 0.02)                 # the maxilla
    F.add(Ell((0, 0.002, -0.09), (0.038, 0.0135, 0.024)), 0.01)                # the alveolar shelf the teeth stand in
    for s_ in (-1.0, 1.0):
        F.add(RoundCone((s_ * 0.046, 0.046, -0.09), (s_ * 0.07, 0.044, -0.05), 0.0155, 0.0115), 0.012)    # the zygomatic arch, carrying out to the side
        F.add(RoundCone((s_ * 0.07, 0.044, -0.05), (s_ * 0.078, 0.052, -0.004), 0.0075, 0.0065), 0.008)
        F.add(Ell((s_ * 0.05, 0.036, -0.078), (0.02, 0.017, 0.02)), 0.014)     # the malar: fills the hollow under the eye in three-quarter view
        F.add(Ell((s_ * 0.046, 0.01, 0.03), (0.014, 0.02, 0.03)), 0.02)        # the mastoid
    if not carve:
        return F
    for s_ in (-1.0, 1.0):
        F.sub(Ell((s_ * 0.0375, 0.062, -0.102), (0.0205, 0.02, 0.05), (0.0, s_ * 0.12, 0.0)), 0.003)   # the orbits: round, deep, apart
        F.sub(Ell((s_ * 0.098, 0.084, -0.03), (0.024, 0.032, 0.05)), 0.01)     # the temple's hollow
    F.sub(Ell((0, 0.03, -0.1), (0.009, 0.015, 0.05)), 0.003)                  # the nasal opening: pear-shaped, narrow above, wide below
    F.sub(Ell((0, 0.02, -0.1), (0.0145, 0.01, 0.05)), 0.003)
    if broken:
        F.sub(Ell((0.076, 0.13, -0.004), (0.046, 0.034, 0.06), (0.0, 0.3, -0.4)), 0.002)        # the right temple stove in
        F.sub(Ell((0.088, 0.05, -0.078), (0.032, 0.03, 0.04), (0.0, 0.5, 0.0)), 0.002)          # the cheek gone
    return F


def femur_field():
    F = Field()
    F.add(RoundCone((0, 0.0, -0.2), (0, 0.004, 0.08), 0.0185, 0.0125), 0.02)                # shaft, flaring toward the head end
    F.add(RoundCone((0, 0.004, 0.08), (0, 0.0, 0.2), 0.0125, 0.021), 0.02)
    for s in (-1.0, 1.0):                                                                   # the knee end: two condyles
        F.add(Ell((s * 0.0185, -0.004, 0.213), (0.0195, 0.0215, 0.024)), 0.012)
    F.add(RoundCone((0, 0.0, -0.2), (0.024, 0.012, -0.226), 0.0165, 0.0135), 0.012)          # the neck, out to one side
    F.add(Ell((0.031, 0.016, -0.234), (0.0215, 0.0215, 0.0215)), 0.01)                       # the head
    F.add(Ell((-0.013, -0.006, -0.205), (0.0165, 0.02, 0.02)), 0.012)                       # the trochanter
    F.sub(Ell((0.0, 0.0, 0.232), (0.012, 0.03, 0.01)), 0.006)                               # the notch between the condyles
    return F


def vertebra_field():
    F = Field()
    F.add(Ell((0, 0, 0), (0.03, 0.022, 0.028)), 0.01)                                        # the body
    for s in (-1.0, 1.0):
        F.add(RoundCone((s * 0.018, 0.012, 0.022), (s * 0.02, 0.014, 0.036), 0.007, 0.007), 0.008)      # the arch's pillars
        F.add(RoundCone((s * 0.02, 0.0, 0.012), (s * 0.058, 0.006, 0.022), 0.0085, 0.0045), 0.008)       # transverse processes
    F.add(RoundCone((-0.02, 0.014, 0.036), (0.02, 0.014, 0.036), 0.007, 0.007), 0.008)       # the arch's top
    F.add(RoundCone((0, 0.014, 0.036), (0, 0.032, 0.066), 0.0085, 0.004), 0.008)             # the spine
    F.sub(Ell((0, 0.0, 0.034), (0.011, 0.012, 0.012)), 0.004)                                # the canal
    return F


# ------------------------------------------------------------------------------------------ colour

def colour(P, kind):
    """White bone, dark in the sockets, brown where it is broken, grime in the creases. P in game space."""
    n = len(P)
    c = np.ones((n, 3), dtype=np.float32)
    g = 0.86 + 0.14 * Q.fbm(P, 38.0, 3, seed=5)
    c *= g[:, None]
    if kind.startswith("Skull"):
        dark = np.zeros(n, dtype=np.float32)
        for s in (-1.0, 1.0):
            q = (P - np.array([s * 0.0375, 0.062, -0.09])) / np.array([0.0275, 0.0255, 0.05])
            dark = np.maximum(dark, 1.0 - smooth(0.85, 1.25, np.sqrt((q * q).sum(1))))
        q = (P - np.array([0, 0.026, -0.09])) / np.array([0.0175, 0.026, 0.05])
        dark = np.maximum(dark, 1.0 - smooth(0.85, 1.25, np.sqrt((q * q).sum(1))))
        c *= (1.0 - 0.9 * dark)[:, None]
        # teeth: a touch yellower; the gaps between darkest; the underside and the creases of the face grimier
        tooth = smooth(0.0, 0.01, 0.014 - np.abs(P[:, 1] + 0.01)) * smooth(0.082, 0.098, -P[:, 2]) + smooth(0.0, 0.01, 0.014 - np.abs(P[:, 1] + 0.04)) * smooth(0.075, 0.095, -P[:, 2])
        c[:, 2] *= 1.0 - 0.12 * tooth
        under = smooth(0.06, 0.0, P[:, 1])
        c *= (1.0 - 0.3 * under)[:, None]
        if kind == "Skull1":                                                     # the break: old brown where the bone is open
            for ctr, r in (((0.074, 0.138, -0.004), 0.06), ((0.082, 0.05, -0.078), 0.04)):
                d = np.sqrt(((P - np.array(ctr)) ** 2).sum(1))
                br = 1.0 - smooth(r * 0.75, r * 1.12, d)
                c[:, 0] *= 1.0 - 0.3 * br
                c[:, 1] *= 1.0 - 0.45 * br
                c[:, 2] *= 1.0 - 0.6 * br
    else:
        c *= (0.92 + 0.08 * Q.fbm(P, 90.0, 2, seed=9))[:, None]
    return np.clip(c, 0.0, 1.0)


# ------------------------------------------------------------------------------------------ objects

def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def make_obj(name, P, faces, kind, ntris=None, weight=None, sharp=0.0):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in to_blender(P)], [], [tuple(int(i) for i in f) for f in faces])
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    if ntris:
        decimate_to(ob, ntris, weight)
    paint(ob, kind)
    if sharp > 0.0:
        ob.data.set_sharp_from_angle(angle=math.radians(sharp))
    return ob


def decimate_to(ob, target, weight=None):
    bpy.context.view_layer.objects.active = ob
    md = ob.modifiers.new("dec", 'DECIMATE')
    md.ratio = max(0.0002, min(1.0, target / max(tris(ob), 1)))
    md.use_collapse_triangulate = True
    if weight is not None:
        vg = ob.vertex_groups.new(name="keep")
        for v in ob.data.vertices:
            vg.add([v.index], float(weight(from_blender(np.array([v.co[:]], dtype=np.float32))[0])), 'REPLACE')
        md.vertex_group = "keep"
        md.vertex_group_factor = 2.5
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=md.name)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def paint(ob, kind):
    me = ob.data
    P = from_blender(np.array([v.co[:] for v in me.vertices], dtype=np.float32))
    cols = colour(P, kind)
    if "Col" in me.color_attributes:
        me.color_attributes.remove(me.color_attributes["Col"])
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    for i in range(len(me.vertices)):
        ca.data[i].color = (float(cols[i, 0]), float(cols[i, 1]), float(cols[i, 2]), 1.0)
    me.color_attributes.active_color = ca
    for p in me.polygons:
        p.use_smooth = True


def sdf_piece(name, F, voxel, near_tris, far_tris, kind, weight=None):
    P, quads = Q.mesh(F, voxel=voxel, relax=3, log=lambda *a: None)
    near = make_obj(name + "__bone", P, quads, kind, near_tris, weight)
    far = make_obj(name + "Far__bone", P, quads, kind, far_tris, weight)
    print("BONE", name, "sdf quads", len(quads), "near", tris(near), "far", tris(far))
    return near, far



# ------------------------------------------------------------------------------------------ the skull's cage
# A skull is a hand-built low-poly cage (rings from the face to the back of the vault, finer over the face) shrunk onto the
# sculpt, because collapsing a dense mesh smears the sockets: rays from the middle of the head find the carved surface, so
# the orbits, the nasal opening and the temples are real pits in the cage. The teeth are their own small pieces; the jaw is a
# lofted U. The mid and far levels shrink onto the solid and press their sockets into their few vertices.

THETA_NEAR = [0, 8, 16, 25, 35, 47, 62, 80, 102, 126, 150, 180]
THETA_MID = [0, 16, 34, 60, 95, 135, 180]
THETA_FAR = [0, 22, 60, 110, 180]
CENTRE = np.array([0.0, 0.062, -0.005])
ZK = 0.9
ORBIT = [(s_ * 0.0375, 0.062, -0.09) for s_ in (-1.0, 1.0)]
TOOTH_XS = [(k - 2.5) * 0.0098 for k in range(6)]


def cage_points(F, thetas, lons):
    dirs = []
    for t in thetas:
        th = math.radians(t)
        if t in (0, 180):
            dirs.append((0.0, 0.0, -math.cos(th)))
        else:
            for k in range(lons):
                ph = math.tau * k / lons
                dirs.append((math.sin(th) * math.cos(ph), math.sin(th) * math.sin(ph), -math.cos(th)))
    dirs = np.array(dirs, dtype=np.float32)
    steps = np.arange(0.004, 0.21, 0.001, dtype=np.float32)
    P = CENTRE[None, None, :] + dirs[:, None, :] * steps[None, :, None]
    d = F.eval(P.reshape(-1, 3).astype(np.float32)).reshape(len(dirs), len(steps))
    out = []
    for i in range(len(dirs)):
        j = int(np.argmax(d[i] > 0.0))
        if d[i, j] <= 0.0:
            j = len(steps) - 1
        j = max(j, 1)
        a, b = steps[j - 1], steps[j]
        da, db = d[i, j - 1], d[i, j]
        t = a + (b - a) * (-da / (db - da + 1e-9))
        out.append(CENTRE + dirs[i] * t)
    return np.array(out, dtype=np.float32)


def cage_faces(thetas, lons):
    rings = len(thetas) - 2
    faces = []
    base = 1                                              # vertex 0 is the front pole
    for k in range(lons):
        faces.append([0, base + (k + 1) % lons, base + k])
    for r in range(rings - 1):
        a = base + r * lons
        b = a + lons
        for k in range(lons):
            k2 = (k + 1) % lons
            faces.append([a + k, a + k2, b + k2, b + k])
    last = base + (rings - 1) * lons
    back = base + rings * lons
    for k in range(lons):
        faces.append([last + k, last + (k + 1) % lons, back])
    return faces


def press(P, broken, sockets=True):
    """The sockets and the nasal opening pressed into a cage that was shrunk onto the solid (mid and far levels)."""
    P = P.copy()
    if sockets:
        for c in ORBIT:
            d = np.sqrt(((P[:, 0] - c[0]) / 0.027) ** 2 + ((P[:, 1] - c[1]) / 0.025) ** 2)
            m = (d < 1.0) & (P[:, 2] < -0.04)
            P[m, 2] += 0.04 * (1.0 - d[m] ** 2) ** 0.6
        d = np.sqrt((P[:, 0] / 0.0135) ** 2 + ((P[:, 1] - 0.028) / 0.024) ** 2)
        m = (d < 1.0) & (P[:, 2] < -0.05)
        P[m, 2] += 0.034 * (1.0 - d[m] ** 2) ** 0.6
    if broken:
        for ctr, r, dep, dirv in (((0.076, 0.11, -0.004), 0.045, 0.017, np.array([-1.0, -0.4, 0.0])), ((0.088, 0.05, -0.078), 0.036, 0.03, np.array([-1.0, 0.0, 0.3]))):
            dd = np.sqrt(((P - np.array(ctr)) ** 2).sum(1))
            m = dd < r
            dirv = dirv / np.linalg.norm(dirv)
            P[m] += dirv[None, :] * (dep * (1.0 - (dd[m] / r) ** 2))[:, None]
    return P


def tooth(cx, cy, cz, w, t, h, yaw):
    """One tooth: a tapered block, its crown toward -Y (down), the root in the bone; 10 triangles (no back face needed)."""
    c, s_ = math.cos(yaw), math.sin(yaw)
    def rot(x, z):
        return (cx + x * c - z * s_, cz + x * s_ + z * c)
    pts = []
    for (x, z, y) in ((-w / 2, -t / 2, cy + h * 0.15), (w / 2, -t / 2, cy + h * 0.15), (w / 2, t / 2, cy + h * 0.15), (-w / 2, t / 2, cy + h * 0.15),
                      (-w * 0.4, -t * 0.4, cy - h * 0.85), (w * 0.4, -t * 0.4, cy - h * 0.85), (w * 0.4, t * 0.4, cy - h * 0.85), (-w * 0.4, t * 0.4, cy - h * 0.85)):
        rx, rz = rot(x, z)
        pts.append((rx, y, rz))
    faces = [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7]]
    return pts, faces


def teeth(y_root, upper, z0, arc):
    """Six teeth along an arch (x spread, curving back toward the molars)."""
    verts, faces = [], []
    for x in TOOTH_XS:
        z = z0 + abs(x) * arc
        yaw = math.atan2(-x * arc * 0.8, 1.0)
        pts, fs = tooth(x, y_root, z, 0.0092, 0.0068, 0.0125 if upper else 0.0115, yaw)
        base = len(verts)
        verts += pts
        faces += [[i + base for i in f] for f in fs]
    return np.array(verts, dtype=np.float32), faces


def jaw_cage(sections=6, step=1):
    """The mandible: a lofted U (the rami, the angles, the body, the chin), left to right. The bone is about 1.1 cm thick
    (w is half the thickness), the rami plates 3 cm front to back, the chin heavier."""
    dy = -0.008
    half = [(0.057, 0.034 + dy, 0.004, 0.0056, 0.016), (0.055, 0.004 + dy, -0.018, 0.0062, 0.015), (0.047, -0.034 + dy, -0.054, 0.0058, 0.0125),
            (0.03, -0.047 + dy, -0.084, 0.0058, 0.0125), (0.0, -0.051 + dy, -0.1, 0.0068, 0.0158)]
    left = [(-x, y, z, w, h) for (x, y, z, w, h) in half]
    right = [(x, y, z, w, h) for (x, y, z, w, h) in half[::-1][1:]]
    path = (left + right)
    if step == 2:
        path = [path[i] for i in (0, 2, 4, 6, 8)]
    verts, faces = [], []
    n = len(path)
    up = np.array([0.0, 1.0, 0.0])
    for i, (x, y, z, w, h) in enumerate(path):
        pa = np.array(path[max(i - 1, 0)][:3])
        pb = np.array(path[min(i + 1, n - 1)][:3])
        t = pb - pa
        t /= np.linalg.norm(t)
        side = np.cross(t, up)
        if np.linalg.norm(side) < 0.3:
            side = np.array([1.0, 0.0, 0.0])
        side /= np.linalg.norm(side)
        fwd = np.cross(side, t)
        fwd /= np.linalg.norm(fwd)
        p = np.array([x, y, z])
        for k in range(sections):
            a_ = math.tau * k / sections
            verts.append(p + side * math.cos(a_) * w + fwd * math.sin(a_) * h)
    m = sections
    for i in range(n - 1):
        for k in range(m):
            a, b = i * m + k, i * m + (k + 1) % m
            faces.append([a, b, b + m, a + m])
    faces.append(list(range(m))[::-1])
    faces.append([(n - 1) * m + k for k in range(m)])
    return np.array(verts, dtype=np.float32), faces


def join(parts):
    P = np.zeros((0, 3), dtype=np.float32)
    faces = []
    for (V, f) in parts:
        faces += [[i + len(P) for i in fc] for fc in f]
        P = np.concatenate([P, np.asarray(V, dtype=np.float32)])
    return P, faces


def socketize(P, faces, regions):
    """Real sockets: the cage faces inside each region are inset and pushed back, so a rim, a wall and a dark floor stand
    where a pit was only a pulled-in vertex. regions: (cx, cy, rx, ry, depth) in game space, over the face (z < -0.05)."""
    bm = bmesh.new()
    vs = [bm.verts.new(tuple(v)) for v in P]
    for f in faces:
        bm.faces.new([vs[i] for i in f])
    bm.faces.ensure_lookup_table()
    for (cx, cy, rx, ry, depth) in regions:
        sel = []
        for f in bm.faces:
            c = f.calc_center_median()
            if c.z < -0.05 and ((c.x - cx) / rx) ** 2 + ((c.y - cy) / ry) ** 2 <= 1.0:
                sel.append(f)
        if not sel:
            continue
        bmesh.ops.inset_region(bm, faces=sel, thickness=0.0028, depth=0.0, use_even_offset=True, use_boundary=True)
        inner = set()
        for f in sel:
            if f.is_valid:
                inner.update(f.verts)
        for v in inner:
            v.co.z += depth
    bm.verts.index_update()
    out = np.array([v.co[:] for v in bm.verts], dtype=np.float32)
    fl = [[v.index for v in f.verts] for f in bm.faces]
    bm.free()
    return out, fl


def zj(jf):
    J, f = jf
    J = J.copy()
    J[:, 2] = (J[:, 2] + 0.005) * ZK - 0.005
    return J, f


def skull_piece(name, jaw, broken):
    solid = skull_field(False, carve=False)
    out = []
    for suffix, thetas, lons, level in (("__bone", THETA_NEAR, 14, 0), ("Mid__bone", THETA_MID, 10, 1), ("Far__bone", THETA_FAR, 6, 2)):
        P = cage_points(solid, thetas, lons)
        P[:, 2] = (P[:, 2] + 0.005) * ZK - 0.005          # (the sculpt is 0.223 long: pressed to 0.2, a human's 1 : 0.78 against the width)
        parts = [(P, cage_faces(thetas, lons))]
        if level == 0:
            sockets = [(c[0], c[1], 0.0235, 0.0225, 0.034) for c in ORBIT] + [(0.0, 0.034, 0.0095, 0.012, 0.03), (0.0, 0.019, 0.0165, 0.007, 0.03)]
            P, fc = socketize(P, cage_faces(thetas, lons), sockets)
            if broken:
                P = press(P, True, False)
            parts = [(P, fc)]
        if level == 2:
            P = press(P, broken)
            parts = [(P, cage_faces(thetas, lons))]
        if level == 0:
            parts.append(teeth(-0.0055, True, -0.0905, 0.6))
            if jaw:
                parts.append(zj(jaw_cage(6)))
                parts.append(teeth(-0.0335, False, -0.085, 0.5))
        elif level == 1:
            P, fc = socketize(P, cage_faces(thetas, lons), [(c[0], c[1], 0.03, 0.028, 0.03) for c in ORBIT])
            if broken:
                P = press(P, True, False)
            parts = [(P, fc)]
            if jaw:
                parts.append(zj(jaw_cage(3, 2)))
        ob = make_obj(name + suffix, *join(parts), name, sharp=65.0 if level == 0 else 0.0)
        out.append(ob)
    bb = np.array([v.co[:] for v in out[0].data.vertices])
    bb = from_blender(bb)
    sk = bb[bb[:, 1] > 0.0]            # (the vault and the face, no jaw)
    print("SKULL %s  L %.3f  W %.3f  H %.3f" % (name, np.ptp(sk[:, 2]), np.ptp(sk[:, 0]), np.ptp(bb[:, 1])))
    print("BONE", name, "near", tris(out[0]), "mid", tris(out[1]), "far", tris(out[2]))
    return out


def rib():
    """A flattened arc (the old rib's curve), triangular in section: 4 segments, 26 triangles."""
    pts, rad = [], []
    n = 5
    for i in range(n):
        a = i / (n - 1) * 2.2
        pts.append(np.array([math.sin(a) * 0.17, 0.0, -math.cos(a) * 0.17 + 0.08]))
        rad.append(0.0105 - 0.0045 * i / (n - 1) if i < n - 1 else 0.0055)
    rad = [0.0105, 0.0112, 0.0095, 0.0075, 0.0055]
    verts, faces = [], []
    for i, p in enumerate(pts):
        t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        t /= np.linalg.norm(t)
        side = np.cross(t, np.array([0.0, 1.0, 0.0]))
        side /= np.linalg.norm(side)
        up = np.array([0.0, 1.0, 0.0])
        r = rad[i]
        # a flat strip: wide in the plane of the arc, thin across it; three corners (a rounded wedge once smoothed)
        for a in (math.radians(90), math.radians(210), math.radians(330)):
            verts.append(p + side * math.cos(a) * r * 1.0 + up * math.sin(a) * r * 0.62)
    for i in range(n - 1):
        for k in range(3):
            a, b = i * 3 + k, i * 3 + (k + 1) % 3
            faces.append([a, b, b + 3, a + 3])
    faces.append([0, 1, 2])
    faces.append([(n - 1) * 3 + 2, (n - 1) * 3 + 1, (n - 1) * 3])
    P = np.array(verts, dtype=np.float32)
    return make_obj("Rib__bone", P, faces, "Rib")


# ------------------------------------------------------------------------------------------ export and preview

def export(objs):
    flicker_lib.fix_objects(objs, label="ossuary_bones")
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    kw = dict(filepath=OUT, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
              export_materials='NONE', export_normals=True, export_texcoords=False, export_tangents=False)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color='ACTIVE', **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
    print("EXPORTED", OUT)


def render(near, far):
    from mathutils import Vector
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 24
    sc.cycles.use_denoising = True
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.1, 0.1, 0.13, 1)
    m = bpy.data.materials.new("pv")
    m.use_nodes = True
    nt = m.node_tree
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    mul = nt.nodes.new("ShaderNodeMixRGB")
    mul.blend_type = 'MULTIPLY'
    mul.inputs[0].default_value = 1.0
    mul.inputs[1].default_value = (0.92, 0.86, 0.72, 1)
    nt.links.new(vc.outputs[0], mul.inputs[2])
    bsdf = nt.nodes["Principled BSDF"]
    nt.links.new(mul.outputs[0], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    for o in near + far:
        o.data.materials.append(m)
    bpy.ops.mesh.primitive_plane_add(size=3, location=(0.2, 0, -0.075))
    g = bpy.context.active_object
    gm = bpy.data.materials.new("g")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.08, 0.07, 0.06, 1)
    g.data.materials.append(gm)
    for n, rot, e, c in (("key", (math.radians(55), 0, math.radians(-35)), 4.0, (1.0, 0.82, 0.6)), ("fill", (math.radians(70), 0, math.radians(150)), 1.2, (0.6, 0.7, 1.0))):
        ld = bpy.data.lights.new(n, 'SUN')
        ld.energy = e
        ld.color = c
        lo = bpy.data.objects.new(n, ld)
        lo.rotation_euler = rot
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam

    def shoot(name, loc, tgt, lens, size):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        cd.lens = lens
        sc.render.resolution_x, sc.render.resolution_y = size
        sc.render.filepath = os.path.join(PREVIEW, name + ".png")
        bpy.ops.render.render(write_still=True)

    # the skulls (game -Z = Blender +Y: the face looks to +Y; the camera stands there)
    for o in near + far:
        o.location = Vector((0, 0, 0))
    names = {o.name.split("__")[0]: o for o in near + far}
    for o in near + far:
        o.hide_render = True
    for nm, off in (("Skull0", -0.25), ("Skull0Far", -0.25), ("Skull1", 0.0), ("Skull1Far", 0.0)):
        names[nm].location = Vector((off, 0, 0))
    lineup = [("Skull0", -0.25), ("Skull1", 0.0), ("Femur", 0.3), ("Rib", 0.55), ("Vertebra", 0.7)]
    for nm, x in lineup:
        names[nm].location = Vector((x, 0, 0))
        names[nm].hide_render = False
    shoot("lineup_front", (0.2, 1.3, 0.28), (0.2, 0, 0.06), 55, (1500, 560))
    shoot("lineup_top", (0.2, 0.3, 1.2), (0.2, 0, 0.0), 50, (1500, 560))
    for nm, x in (("Skull0", -0.25), ("Skull1", 0.0)):
        for o in near + far:
            o.hide_render = True
        names[nm].hide_render = False
        for tag, loc in (("front", (x, 0.7, 0.06)), ("three", (x + 0.45, 0.5, 0.1)), ("side", (x + 0.7, 0.0, 0.06)), ("back", (x - 0.3, -0.6, 0.12)), ("far2m", (x + 0.9, 1.5, 0.5))):
            shoot("%s_%s" % (nm, tag), loc, (x, 0, 0.05), 70, (800, 800))
    for nm, x in (("Skull0Mid", -0.25), ("Skull0Far", -0.25), ("Skull1Mid", 0.0), ("Skull1Far", 0.0)):
        for o in near + far:
            o.hide_render = True
        names[nm].hide_render = False
        names[nm].location = Vector((x, 0, 0))
        shoot("%s_front" % nm, (x + 0.3, 0.55, 0.15), (x, 0, 0.065), 70, (600, 600))
    # far LODs beside the near ones
    for o in near + far:
        o.hide_render = True
    for i, nm in enumerate(("Skull0", "Skull0Mid", "Skull0Far", "Skull1", "Skull1Mid", "Skull1Far", "Femur", "FemurFar")):
        names[nm].location = Vector((i * 0.24 - 0.9, 0, 0))
        names[nm].hide_render = False
    shoot("lods", (-0.3, 1.5, 0.35), (-0.3, 0, 0.05), 50, (1700, 500))


def face_weight(p):
    """Where the skull's detail is: the face (sockets, nose, cheeks, teeth, jaw) keeps its triangles; the vault gives them up."""
    f = float(smooth(0.0, 0.07, -p[2] + 0.0)) if False else 0.0
    f = max(0.0, min(1.0, (-p[2] - 0.02) / 0.08))
    return 0.15 + 0.85 * f


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    near, far = [], []
    mids = []
    for name, jaw, broken in (("Skull0", True, False), ("Skull1", False, True)):
        n_, m_, f_ = skull_piece(name, jaw, broken)
        near.append(n_)
        mids.append(m_)
        far.append(f_)
    for name, F, vox, nt_, ft_, kind in (("Femur", femur_field(), 0.003, 110, 26, "Femur"),
                                         ("Vertebra", vertebra_field(), 0.0025, 72, 24, "Vertebra")):
        n_, f_ = sdf_piece(name, F, vox, nt_, ft_, kind)
        near.append(n_)
        far.append(f_)
    r = rib()
    near.append(r)
    print("BONE Rib", tris(r))
    export(near + mids + far)
    print("TOTAL near", sum(tris(o) for o in near), "far", sum(tris(o) for o in far))
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        render(near, mids + far)


main()
