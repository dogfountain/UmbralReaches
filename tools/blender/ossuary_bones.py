"""THE OSSUARY'S BONES (replaces the blob-and-tube skulls and bones of world/areas/ossuary/oss_bone_meshes.gd).

Every skull, femur, rib and vertebra of the crypt, the Charnel and the Lower Count is one of these few meshes, set by
the thousand through MultiMeshes (OssKit). So they are modelled once, as signed-distance sculpts (quad_sdf: smooth unions,
carved sockets), meshed with surface nets (the skulls voxel-remeshed closed) and collapsed with the form kept: the brow, the
orbits and the pear-shaped nasal aperture as real sockets, the cheekbones and the arches, the teeth, the separate mandible.

  tools/blender/run.sh ossuary_bones.py -- [--preview DIR]

  art/models/ossuary_bones.glb   per piece `<Name>__bone` (near) and `<Name>Far__bone` (far LOD):
      Skull0  with the jaw, whole          Skull1  no jaw, the right temple stove in, the cheek gone (each + `Mid`)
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

ORBIT = [(s_ * 0.034, 0.062, -0.1) for s_ in (-1.0, 1.0)]


def arch(ax, az, zf, n, a0=1.55):
    """Points (x, z) along the dental arch: an ellipse, front at z = zf, the molars back toward z = zf + az."""
    return [(ax * math.sin(a), zf + az * (1.0 - math.cos(a))) for a in np.linspace(-a0, a0, n)]


UPPER = [(x, -0.0062, z, 0.0042 if abs(x) > 0.02 else 0.0036) for (x, z) in arch(0.029, 0.034, -0.1035, 12)]
LOWER = [(x, -0.0225, z, 0.004 if abs(x) > 0.02 else 0.0034) for (x, z) in arch(0.0265, 0.031, -0.0985, 12)]


def tube(F, pts, k, flat=1.0):
    """A chain of round cones through pts (x, y, z, r): flat squeezes each across its run, horizontally (a plate)."""
    for (a, b) in zip(pts, pts[1:]):
        d = np.array(b[:3]) - np.array(a[:3])
        n = np.array([-d[2], 0.0, d[0]]) if abs(d[0]) + abs(d[2]) > 1e-6 else np.array([1.0, 0.0, 0.0])
        F.add(RoundCone(a[:3], b[:3], a[3], b[3], flat, n), k)


def skull_field(broken=False, carve=True):
    """The cranium and the upper face, a human's, at its final size (0.2 long, 0.15 wide, the vault 0.159 up; +Y up, the
    face to -Z): vault, frontal, occiput, brow ridge, orbits, nasal aperture, zygomatic bones and arches, maxilla, the upper
    teeth on their alveolar arch, mastoids. carve=False: the hull without the sockets, the break and the teeth (depth under it darkens them)."""
    F = Field()
    F.add(Ell((0, 0.085, 0.01), (0.07, 0.074, 0.085)), 0.02)                   # the vault
    F.add(Ell((0, 0.094, -0.036), (0.058, 0.06, 0.058)), 0.03)                 # the frontal: the forehead
    F.add(Ell((0, 0.066, 0.05), (0.056, 0.052, 0.045)), 0.03)                  # the occiput
    F.add(Ell((0, 0.03, 0.02), (0.054, 0.032, 0.064)), 0.03)                    # the cranial base
    for s_ in (-1.0, 1.0):
        tube(F, [(0.0, 0.083, -0.104, 0.0085), (s_ * 0.03, 0.087, -0.1, 0.009), (s_ * 0.052, 0.084, -0.086, 0.007)], 0.008)   # the brow ridge
        F.add(Ell((s_ * 0.05, 0.044, -0.084), (0.017, 0.016, 0.015)), 0.012)   # the zygomatic bone (the cheekbone)
        F.add(RoundCone((s_ * 0.055, 0.074, -0.088), (s_ * 0.052, 0.044, -0.088), 0.006, 0.008), 0.008)   # the orbit's outer rim
        tube(F, [(s_ * 0.056, 0.041, -0.078, 0.0085), (s_ * 0.068, 0.04, -0.045, 0.0072), (s_ * 0.062, 0.042, -0.004, 0.0068)], 0.008, 0.55)  # the arch
        F.add(Ell((s_ * 0.049, 0.016, 0.026), (0.01, 0.016, 0.011)), 0.012)    # the mastoid
    F.add(Ell((0, 0.056, -0.088), (0.05, 0.042, 0.024)), 0.02)                 # the face block: the orbits' frame
    F.add(Ell((0, 0.054, -0.106), (0.007, 0.012, 0.006)), 0.008)               # the nasal bones
    F.add(Ell((0, 0.02, -0.088), (0.034, 0.026, 0.022)), 0.02)                 # the maxilla
    tube(F, [(x, 0.002, z, 0.0062) for (x, z) in arch(0.028, 0.034, -0.1, 9)], 0.006)   # the alveolar arch
    for s_ in (-1.0, 1.0):
        F.sub(Ell((s_ * 0.084, 0.088, -0.03), (0.02, 0.03, 0.04)), 0.02)       # the temple flattens
        F.sub(Ell((s_ * 0.05, 0.015, -0.1), (0.014, 0.012, 0.016)), 0.01)       # the canine fossa under the cheek
    if not carve:
        F.add(Ell((0, -0.006, -0.088), (0.03, 0.008, 0.02)), 0.004)            # (the hull fills between the teeth)
        return F
    for (x, y, z, r) in UPPER:                                                # the upper teeth (Skull1 has lost three)
        if broken and x in (UPPER[2][0], UPPER[6][0], UPPER[10][0]):
            continue
        F.add(Box((x, y, z), (r * 0.92, 0.0064, r * 0.92), 0.0022), 0.0015)
    for s_ in (-1.0, 1.0):
        F.sub(Ell((s_ * 0.034, 0.062, -0.104), (0.019, 0.0175, 0.036)), 0.004)   # the orbits: round-square, deep, apart
    F.sub(Ell((0, 0.031, -0.11), (0.0075, 0.015, 0.03)), 0.003)               # the nasal aperture: pear-shaped, narrow above,
    F.sub(Ell((0, 0.022, -0.11), (0.0115, 0.0085, 0.03)), 0.003)              # wide below
    if broken:
        F.sub(Ell((0.074, 0.125, -0.004), (0.04, 0.03, 0.05)), 0.003)          # the right temple stove in
        F.sub(Ell((0.07, 0.04, -0.08), (0.02, 0.02, 0.03)), 0.003)             # the right cheek gone
    return F


def jaw_field(carve=True):
    """The mandible, apart from the skull: the body a slab-sided U with the chin, the angles, the rami up to the condyles
    (in front of the mastoids), the coronoid processes under the arches; the lower teeth on its alveolar arch."""
    F = Field()
    body = [(x, -0.042, z, 0.0145) for (x, z) in arch(0.027, 0.032, -0.0975, 9)]
    tube(F, [(-0.047, -0.047, -0.016, 0.012)] + body + [(0.047, -0.047, -0.016, 0.012)], 0.006, 0.4)   # the body: a slab-sided U
    F.add(Ell((0, -0.057, -0.1), (0.012, 0.007, 0.006)), 0.008)                # the chin
    for s_ in (-1.0, 1.0):
        tube(F, [(s_ * 0.048, -0.045, -0.014, 0.014), (s_ * 0.051, 0.0, -0.002, 0.0095)], 0.008, 0.32)         # the ramus
        F.add(Ell((s_ * 0.052, 0.008, 0.001), (0.01, 0.005, 0.0055)), 0.006)   # the condyle
        tube(F, [(s_ * 0.049, -0.026, -0.018, 0.012), (s_ * 0.05, 0.016, -0.027, 0.0065)], 0.01, 0.38)          # the coronoid
    if carve:
        for (x, y, z, r) in LOWER:
            F.add(Box((x, y, z), (r * 0.92, 0.006, r * 0.92), 0.0022), 0.0015)
    else:
        F.add(Ell((0, -0.02, -0.084), (0.027, 0.008, 0.018)), 0.004)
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

def skull_dark(P, N, broken):
    """How dark each skull vertex is: depth under the uncarved hull (the orbits, the nasal aperture, the break), the seams
    between the teeth, and an occlusion term along the normal (under the arches, the jaw against the skull)."""
    hull = np.minimum(skull_field(broken, carve=False).eval_culled(P), jaw_field(False).eval_culled(P))
    dark = smooth(0.0005, 0.0045, -hull)
    occ = np.zeros(len(P), dtype=np.float32)
    for dd in (0.003, 0.007, 0.014):
        occ += np.clip((dd - np.minimum(skull_field(broken).eval_culled(P + N * dd), jaw_field().eval_culled(P + N * dd))) / dd, 0.0, 1.0) / 3.0
    for row in (UPPER, LOWER):
        C = np.array([(x, z) for (x, _y, z, _r) in row])
        R = np.array([r for (*_, r) in row])
        y0 = row[0][1]
        d = np.sqrt(((P[:, None, [0, 2]] - C[None]) ** 2).sum(2)) / R[None]
        d.sort(1)
        seam = smooth(0.8, 1.05, d[:, 0]) * smooth(1.6, 1.15, d[:, 1]) * smooth(0.012, 0.004, np.abs(P[:, 1] - y0))
        dark = np.maximum(dark, 0.75 * seam)
    return np.clip(np.maximum(dark, 0.8 * occ), 0.0, 1.0)


def colour(P, kind, dark=None):
    """White bone, dark in the sockets, brown where it is broken, grime in the creases. P in game space."""
    n = len(P)
    c = np.ones((n, 3), dtype=np.float32)
    g = 0.86 + 0.14 * Q.fbm(P, 38.0, 3, seed=5)
    c *= g[:, None]
    if kind.startswith("Skull"):
        if dark is not None:
            c *= (0.04 + 0.96 * (1.0 - dark) ** 2)[:, None]          # (linear: a socket floor near black)
        # teeth: a touch yellower; the underside grimier
        tooth = smooth(0.012, 0.004, np.minimum(np.abs(P[:, 1] - UPPER[0][1]), np.abs(P[:, 1] - LOWER[0][1]))) * smooth(0.06, 0.075, -P[:, 2])
        c[:, 2] *= 1.0 - 0.14 * tooth
        under = smooth(0.04, -0.03, P[:, 1])
        c *= (1.0 - 0.25 * under)[:, None]
        if kind == "Skull1":                                                     # the break: old brown where the bone is open
            for ctr, r in (((0.074, 0.125, -0.004), 0.05), ((0.07, 0.04, -0.08), 0.032)):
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


def make_obj(name, P, faces, kind, ntris=None, weight=None, sharp=0.0, dark_fn=None, remesh=0.0):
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
    if remesh > 0.0:                                      # (surface nets leave a few non-manifold edges at thin seams: OpenVDB closes them)
        md = ob.modifiers.new("vox", 'REMESH')
        md.mode, md.voxel_size = 'VOXEL', remesh
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=md.name)
    if ntris:
        decimate_to(ob, ntris, weight)
    paint(ob, kind, dark_fn)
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
    bmesh.ops.dissolve_degenerate(bm, dist=2e-5, edges=bm.edges)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()


def paint(ob, kind, dark_fn=None):
    me = ob.data
    P = from_blender(np.array([v.co[:] for v in me.vertices], dtype=np.float32))
    N = from_blender(np.array([v.normal[:] for v in me.vertices], dtype=np.float32))
    cols = colour(P, kind, dark_fn(P, N) if dark_fn else None)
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



# ------------------------------------------------------------------------------------------ the skulls
# Near and mid (W63, 1 Dec: the shrunk cage read as a balloon with a slit and a loop): the sculpt meshed with surface nets
# and collapsed with the form kept (near ~2.5k triangles, mid ~0.7k), the mandible its own closed piece. Far: a low cage of
# rings shrunk onto the hull with the sockets pressed in (the Ossuary's MultiMeshes past their mid range).

THETA_FAR = [0, 22, 60, 110, 180]
CENTRE = np.array([0.0, 0.062, -0.005])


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


def press(P, broken):
    """The sockets and the nasal opening pressed into the far cage."""
    P = P.copy()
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


def join(objs, name):
    """Join Blender objects into the first, renamed `name`."""
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    objs[0].name = objs[0].data.name = name
    return objs[0]


def skull_piece(name, jaw, broken):
    dark = lambda P, N: skull_dark(P, N, broken)
    out = []
    for suffix, vox, n_skull, n_jaw in (("__bone", 0.0013, 1900, 650), ("Mid__bone", 0.0024, 520, 180)):
        P, q = Q.mesh(skull_field(broken), voxel=vox, relax=3, log=lambda *a: None)
        parts = [make_obj(name + suffix, P, q, name, n_skull, dark_fn=dark, remesh=vox)]
        if jaw:
            P, q = Q.mesh(jaw_field(), voxel=vox, relax=3, log=lambda *a: None)
            parts.append(make_obj(name + suffix + "_jaw", P, q, name, n_jaw, dark_fn=dark, remesh=vox))
        out.append(join(parts, name + suffix))
    P = press(cage_points(skull_field(broken, carve=False), THETA_FAR, 6), broken)
    out.append(make_obj(name + "Far__bone", P, cage_faces(THETA_FAR, 6), name, dark_fn=dark))
    bb = from_blender(np.array([v.co[:] for v in out[0].data.vertices]))
    print("SKULL %s  min %s  max %s" % (name, np.round(bb.min(0), 3), np.round(bb.max(0), 3)))
    print("BONE", name, "near", tris(out[0]), "mid", tris(out[1]), "far", tris(out[2]))
    return out


def rib(far=False):
    """A flattened arc (the old rib's curve). Near (1 Dec, W63: the wayside bones stand it 3-4x high, where the 26-triangle
    wedge read as a lath): a head knob, a neck, an oval blade widest past the angle, a rounded tip, 8 sides, 10 rings.
    Far: the old wedge, triangular in section, 26 triangles (the Ossuary's MultiMesh LOD past 22 m)."""
    n = 5 if far else 10
    pts = []
    for i in range(n):
        a = i / (n - 1) * 2.2
        pts.append(np.array([math.sin(a) * 0.17, 0.0, -math.cos(a) * 0.17 + 0.08]))
    if far:
        rad, flat, corners = [0.0105, 0.0112, 0.0095, 0.0075, 0.0055], [0.62] * n, (90, 210, 330)
    else:
        # head, neck, then the blade: wide and thin, narrowing to the tip
        rad = [0.0125, 0.0085, 0.0105, 0.0125, 0.0128, 0.0122, 0.011, 0.0094, 0.0076, 0.0052]
        flat = [0.85, 0.7, 0.5, 0.42, 0.4, 0.4, 0.42, 0.45, 0.5, 0.6]
        corners = tuple(22.5 + 45 * k for k in range(8))
    m = len(corners)
    verts, faces = [], []
    for i, p in enumerate(pts):
        t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        t /= np.linalg.norm(t)
        side = np.cross(t, np.array([0.0, 1.0, 0.0]))
        side /= np.linalg.norm(side)
        up = np.array([0.0, 1.0, 0.0])
        # a flat strip: wide in the plane of the arc, thin across it
        for a in corners:
            verts.append(p + side * math.cos(math.radians(a)) * rad[i] + up * math.sin(math.radians(a)) * rad[i] * flat[i])
    for i in range(n - 1):
        for k in range(m):
            a, b = i * m + k, i * m + (k + 1) % m
            faces.append([a, b, b + m, a + m])
    # closed ends: a fan to a point just past each end ring (the head rounded, the tip blunt)
    for end, j, d in ((0, 0, -1.0), (n - 1, n - 1, 1.0)):
        t = pts[min(j + 1, n - 1)] - pts[max(j - 1, 0)]
        t /= np.linalg.norm(t)
        verts.append(pts[j] + t * d * rad[j] * (0.9 if j == 0 else 0.6))
        c = len(verts) - 1
        for k in range(m):
            a, b = j * m + k, j * m + (k + 1) % m
            faces.append([b, a, c] if j == 0 else [a, b, c])
    P = np.array(verts, dtype=np.float32)
    return make_obj("RibFar__bone" if far else "Rib__bone", P, faces, "Rib")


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
    far.append(rib(far=True))
    print("BONE Rib", tris(r))
    export(near + mids + far)
    print("TOTAL near", sum(tris(o) for o in near), "far", sum(tris(o) for o in far))
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        render(near, mids + far)


main()
