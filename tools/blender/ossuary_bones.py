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

def skull_field(jaw, broken, carve=True):
    F = Field()
    F.add(Ell((0, 0.098, 0.012), (0.092, 0.088, 0.108)), 0.03)                 # cranium
    F.add(Ell((0, 0.072, 0.064), (0.076, 0.066, 0.058)), 0.03)                 # occiput
    F.add(Ell((0, 0.12, -0.036), (0.07, 0.05, 0.062)), 0.03)                   # the forehead's dome
    F.add(Ell((0, 0.05, -0.07), (0.064, 0.052, 0.046)), 0.03)                  # the face block
    F.add(RoundCone((-0.064, 0.088, -0.094), (0.064, 0.088, -0.094), 0.0155, 0.0155), 0.02)     # the brow ridge
    F.add(Ell((0, 0.024, -0.086), (0.045, 0.034, 0.034)), 0.02)                # maxilla
    for s in (-1.0, 1.0):
        F.add(RoundCone((s * 0.046, 0.05, -0.096), (s * 0.076, 0.044, -0.046), 0.0135, 0.0105), 0.014)   # the cheekbone and its arch
        F.add(RoundCone((s * 0.076, 0.046, -0.046), (s * 0.078, 0.05, 0.0), 0.007, 0.006), 0.01)
        F.add(Ell((s * 0.049, 0.01, 0.01), (0.014, 0.02, 0.03)), 0.02)       # the mastoid
    F.add(RoundCone((-0.036, -0.0105, -0.093), (0.0, -0.0105, -0.1075), 0.0085, 0.0085), 0.004, tag="tooth")     # the teeth row: one band along the arch
    F.add(RoundCone((0.0, -0.0105, -0.1075), (0.036, -0.0105, -0.093), 0.0085, 0.0085), 0.004, tag="tooth")
    F.add(Ell((0, -0.001, -0.094), (0.039, 0.012, 0.022)), 0.006)           # (the gum the teeth stand in)
    if jaw:
        dy = -0.014                                                         # a little open: the jaw sags
        pts = [(0.056, 0.022 + dy, 0.006), (0.052, -0.012 + dy, -0.024), (0.04, -0.034 + dy, -0.07), (0.016, -0.04 + dy, -0.097)]
        for s in (-1.0, 1.0):
            for a, b, ra, rb in ((0, 1, 0.011, 0.012), (1, 2, 0.012, 0.0125), (2, 3, 0.0125, 0.012)):
                pa, pb = pts[a], pts[b]
                F.add(RoundCone((s * pa[0], pa[1], pa[2]), (s * pb[0], pb[1], pb[2]), ra, rb), 0.012)
        F.add(RoundCone((-0.016, -0.04 + dy, -0.097), (0.016, -0.04 + dy, -0.097), 0.0125, 0.0125), 0.01)
        F.add(RoundCone((-0.03, -0.0235 + dy, -0.092), (0.0, -0.0235 + dy, -0.1015), 0.007, 0.007), 0.004, tag="tooth")
        F.add(RoundCone((0.0, -0.0235 + dy, -0.1015), (0.03, -0.0235 + dy, -0.092), 0.007, 0.007), 0.004, tag="tooth")
    if not carve:
        return F
    # the carves: orbits, nasal cavity, the temple hollows, the foramen and the cranium's underside
    for s in (-1.0, 1.0):
        F.sub(Ell((s * 0.034, 0.064, -0.102), (0.0235, 0.0215, 0.05), (0.0, s * 0.18, s * 0.12)), 0.006)
        F.sub(Ell((s * 0.094, 0.082, 0.004), (0.02, 0.03, 0.04)), 0.01)
    F.sub(Ell((0, 0.036, -0.108), (0.0105, 0.021, 0.04)), 0.004)
    F.sub(Ell((0, 0.02, 0.03), (0.036, 0.03, 0.062)), 0.01)
    if broken:
        F.sub(Ell((0.074, 0.138, -0.004), (0.046, 0.034, 0.06), (0.0, 0.3, -0.4)), 0.002)        # the right temple stove in
        F.sub(Ell((0.082, 0.05, -0.078), (0.03, 0.03, 0.036), (0.0, 0.5, 0.0)), 0.002)           # the cheek gone
        F.sub(Ell((-0.03, 0.02, -0.1), (0.016, 0.016, 0.02)), 0.002)                             # teeth knocked out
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
            q = (P - np.array([s * 0.034, 0.064, -0.102])) / np.array([0.0275, 0.025, 0.06])
            dark = np.maximum(dark, 1.0 - smooth(0.85, 1.25, np.sqrt((q * q).sum(1))))
        q = (P - np.array([0, 0.036, -0.108])) / np.array([0.0125, 0.024, 0.05])
        dark = np.maximum(dark, 1.0 - smooth(0.85, 1.25, np.sqrt((q * q).sum(1))))
        q = (P - np.array([0, 0.02, 0.03])) / np.array([0.04, 0.034, 0.066])
        dark = np.maximum(dark, 0.8 * (1.0 - smooth(0.9, 1.3, np.sqrt((q * q).sum(1)))))
        c *= (1.0 - 0.9 * dark)[:, None]
        # teeth: a touch yellower; the gaps between darkest; the underside and the creases of the face grimier
        tooth = smooth(0.0, 0.01, 0.014 - np.abs(P[:, 1] + 0.01)) * smooth(0.082, 0.098, -P[:, 2])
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


def make_obj(name, P, faces, kind, ntris=None, weight=None):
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
# A skull is a hand-built low-poly cage (clean rings from the face to the back of the vault) shrunk onto the sculpt's solid
# surface (the SDF field above, no carves), because collapsing a dense mesh to 300 triangles smears the sockets; then the orbits,
# the nasal opening, the break are pressed into the cage's own vertices, and the jaw is a lofted U.

THETA_NEAR = [0, 10, 19, 29, 42, 60, 82, 108, 135, 160, 180]
THETA_FAR = [0, 22, 60, 110, 180]
CENTRE = np.array([0.0, 0.062, -0.005])
ORBIT = [(s * 0.034, 0.064, -0.1) for s in (-1.0, 1.0)]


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
    steps = np.arange(0.004, 0.21, 0.002, dtype=np.float32)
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


def press(P, broken):
    """The sockets, the nasal opening and (broken) the stove-in temple and the lost cheek, pressed into the cage's vertices."""
    P = P.copy()
    for c in ORBIT:
        d = np.sqrt(((P[:, 0] - c[0]) / 0.027) ** 2 + ((P[:, 1] - c[1]) / 0.025) ** 2)
        m = (d < 1.0) & (P[:, 2] < -0.04)
        P[m, 2] += 0.036 * (1.0 - d[m] ** 2) ** 0.7
    d = np.sqrt((P[:, 0] / 0.0135) ** 2 + ((P[:, 1] - 0.034) / 0.024) ** 2)
    m = (d < 1.0) & (P[:, 2] < -0.05)
    P[m, 2] += 0.034 * (1.0 - d[m] ** 2) ** 0.7
    if broken:
        for ctr, r, dep, dirv in (((0.074, 0.12, -0.004), 0.05, 0.026, np.array([-1.0, -0.4, 0.0])), ((0.082, 0.05, -0.078), 0.036, 0.03, np.array([-1.0, 0.0, 0.3]))):
            dd = np.sqrt(((P - np.array(ctr)) ** 2).sum(1))
            m = dd < r
            dirv = dirv / np.linalg.norm(dirv)
            P[m] += dirv[None, :] * (dep * (1.0 - (dd[m] / r) ** 2))[:, None]
    return P


def jaw_cage():
    """The mandible: a lofted U (the angle, the body, the chin), four-sided sections, left to right."""
    dy = -0.016
    half = [(0.057, 0.036 + dy, 0.004, 0.006, 0.022), (0.054, 0.0 + dy, -0.02, 0.007, 0.016), (0.044, -0.034 + dy, -0.062, 0.0075, 0.0125),
            (0.024, -0.042 + dy, -0.092, 0.008, 0.0115), (0.0, -0.043 + dy, -0.1, 0.008, 0.011)]
    path = [(-x, y, z, w, h) for (x, y, z, w, h) in half] + [(x, y, z, w, h) for (x, y, z, w, h) in half[::-1][1:]]
    path = path[:5] + [(x, y, z, w, h) for (x, y, z, w, h) in half[::-1][1:]]
    verts, faces = [], []
    n = len(path)
    for i, (x, y, z, w, h) in enumerate(path):
        pa = np.array(path[max(i - 1, 0)][:3])
        pb = np.array(path[min(i + 1, n - 1)][:3])
        t = pb - pa
        t /= np.linalg.norm(t)
        side = np.cross(t, np.array([0.0, 1.0, 0.0]))
        if np.linalg.norm(side) < 1e-6:
            side = np.array([1.0, 0.0, 0.0])
        side /= np.linalg.norm(side)
        up = np.array([0.0, 1.0, 0.0])
        p = np.array([x, y, z])
        for (u, v) in ((1, 0), (0, 1), (-1, 0), (0, -1)):
            verts.append(p + side * u * w * 1.3 + up * v * h * (0.6 if v < 0 else 1.0))
    for i in range(n - 1):
        for k in range(4):
            a, b = i * 4 + k, i * 4 + (k + 1) % 4
            faces.append([a, b, b + 4, a + 4])
    faces.append([3, 2, 1, 0])
    faces.append([(n - 1) * 4, (n - 1) * 4 + 1, (n - 1) * 4 + 2, (n - 1) * 4 + 3])
    return np.array(verts, dtype=np.float32), faces


def skull_piece(name, jaw, broken):
    Fsolid = skull_field(False, False, carve=False)
    out = []
    for thetas, lons, suffix, with_jaw in ((THETA_NEAR, 14, "__bone", jaw), (THETA_FAR, 6, "Far__bone", False)):
        P = cage_points(Fsolid, thetas, lons)
        faces = cage_faces(thetas, lons)
        P = press(P, broken)
        if with_jaw:
            J, jf = jaw_cage()
            faces = faces + [[i + len(P) for i in f] for f in jf]
            P = np.concatenate([P, J])
        ob = make_obj(name + suffix, P, faces, name)
        out.append(ob)
    print("BONE", name, "near", tris(out[0]), "far", tris(out[1]))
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
        for tag, loc in (("front", (x, 0.55, 0.12)), ("three", (x + 0.35, 0.4, 0.2)), ("side", (x + 0.55, 0.0, 0.1)), ("back", (x - 0.2, -0.5, 0.2))):
            shoot("%s_%s" % (nm, tag), loc, (x, 0, 0.065), 70, (800, 800))
    # far LODs beside the near ones
    for o in near + far:
        o.hide_render = True
    for i, nm in enumerate(("Skull0", "Skull0Far", "Skull1", "Skull1Far", "Femur", "FemurFar", "Vertebra", "VertebraFar")):
        names[nm].location = Vector((i * 0.28 - 0.9, 0, 0))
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
    for name, jaw, broken in (("Skull0", True, False), ("Skull1", False, True)):
        n_, f_ = skull_piece(name, jaw, broken)
        near.append(n_)
        far.append(f_)
    for name, F, vox, nt_, ft_, kind in (("Femur", femur_field(), 0.003, 110, 26, "Femur"),
                                         ("Vertebra", vertebra_field(), 0.0025, 72, 24, "Vertebra")):
        n_, f_ = sdf_piece(name, F, vox, nt_, ft_, kind)
        near.append(n_)
        far.append(f_)
    r = rib()
    near.append(r)
    print("BONE Rib", tris(r))
    export(near + far)
    print("TOTAL near", sum(tris(o) for o in near), "far", sum(tris(o) for o in far))
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        render(near, far)


main()
