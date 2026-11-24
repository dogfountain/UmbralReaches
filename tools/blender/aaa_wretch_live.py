"""The Wretch, AAA pass (24 Nov, modelled live in Luke's Blender through the Blender plugin, by the lead).

Body: MakeHuman's base mesh through the MPFB add-on (CC0 output): an aged, minimum-weight, low-muscle figure shaped
with MakeHuman's own targets into a hollowed person (sunken cheeks and temples, eye bags, thin neck, sunken belly, wasted
limbs, long fingers). Its 13k-quad body is the game mesh; a twice-subdivided copy (214k faces) carries the sculpt passes
below and bakes into the game mesh's normal map:
  ribs that curve down round the sides to the costal arch, a sunken belly under it, the hip crests, the sternum
  groove, collarbones with the hollows above them, the neck cords, elbow points, kneecaps, shin ridges, the shoulder
  blades' edges and the vertebrae; then the skin: pores, fine creases, blotches, folds at the elbows, knees, knuckles and
  throat.
Landmarks are MakeHuman's joint cubes (their centres saved on the body as the "joints" custom property).

Run inside Blender (the live session or `blender -b art/blender/aaa_wretch_live.blend --python ...` under
tools/blender/run_guarded.sh):
    import runpy; runpy.run_path("/Users/luke/UmbralReaches/tools/blender/aaa_wretch_live.py", run_name="body")
    ... run_name="sculpt"  (rebuilds Wretch_High from Wretch_Body and applies every pass)
"""
import json
import os

import bpy
import numpy as np

MACRO = {"gender": 0.75, "age": 0.78, "muscle": 0.2, "weight": 0.0, "height": 0.55, "proportions": 0.25}
TARGETS = {
    "cheek/l-cheek-volume-decr": 1.0, "cheek/r-cheek-volume-decr": 1.0, "cheek/l-cheek-bones-incr": 0.8,
    "cheek/r-cheek-bones-incr": 0.8, "cheek/l-cheek-inner-decr": 0.7, "cheek/r-cheek-inner-decr": 0.7,
    "head/head-fat-decr": 1.0, "head/head-age-incr": 0.8, "eyes/l-eye-bag-incr": 1.0, "eyes/r-eye-bag-incr": 1.0,
    "eyes/l-eye-push1-in": 0.6, "eyes/r-eye-push1-in": 0.6, "chin/chin-bones-incr": 0.6, "chin/chin-prominent-incr": 0.4,
    "mouth/mouth-angles-down": 0.7, "mouth/mouth-lowerlip-volume-decr": 0.6, "mouth/mouth-scale-horiz-incr": 0.2,
    "forehead/forehead-temple-decr": 0.8, "nose/nose-hump-incr": 0.5, "nose/nose-point-down": 0.4,
    "neck/measure-neck-circ-decr": 0.8, "neck/neck-trans-forward": 0.5, "stomach/stomach-pregnant-decr": 1.0,
    "stomach/stomach-tone-incr": 0.3, "torso/torso-scale-depth-decr": 0.5, "torso/torso-muscle-pectoral-decr": 0.8,
    "torso/measure-waist-circ-decr": 0.7, "arms/measure-lowerarm-length-incr": 0.5, "arms/measure-upperarm-length-incr": 0.35,
    "legs/measure-knee-circ-incr": 0.35,
}
for _s in ("l", "r"):
    TARGETS.update({
        f"arms/{_s}-upperarm-fat-decr": 1.0, f"arms/{_s}-lowerarm-fat-decr": 1.0, f"arms/{_s}-upperarm-muscle-decr": 0.4,
        f"arms/{_s}-upperarm-shoulder-muscle-decr": 0.5, f"hands/{_s}-hand-fingers-length-incr": 1.0,
        f"hands/{_s}-hand-fingers-diameter-decr": 0.6, f"hands/{_s}-hand-scale-incr": 0.45,
        f"legs/{_s}-upperleg-fat-decr": 1.0, f"legs/{_s}-lowerleg-fat-decr": 1.0, f"legs/{_s}-upperleg-muscle-decr": 0.3,
    })


def body():
    """Wretch_Body: the shaped MakeHuman body, helpers removed, joint landmarks saved."""
    import bmesh
    from mathutils import Vector
    from bl_ext.blender_org.mpfb.services.humanservice import HumanService
    from bl_ext.blender_org.mpfb.services.targetservice import TargetService
    from bl_ext.blender_org.mpfb.services.locationservice import LocationService
    md = TargetService.get_default_macro_info_dict()
    md.update(MACRO)
    h = HumanService.create_human(macro_detail_dict=md)
    h.name = "Wretch_Body"
    tdir = LocationService.get_mpfb_data("targets")
    for k, v in TARGETS.items():
        TargetService.load_target(h, os.path.join(tdir, k + ".target.gz"), weight=v)
    TargetService.bake_targets(h)
    me = h.data
    acc = {}
    for v in me.vertices:
        for gr in v.groups:
            nm = h.vertex_groups[gr.group].name
            if nm.startswith("joint-") and gr.weight > 0.5:
                acc.setdefault(nm[6:], []).append(v.co.copy())
    h["joints"] = json.dumps({k: list(sum(L, Vector()) / len(L)) for k, L in acc.items()})
    bodyg = h.vertex_groups["body"].index
    keep = {v.index for v in me.vertices if any(gr.group == bodyg and gr.weight > 0.5 for gr in v.groups)}
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in keep], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    for m in list(h.modifiers):
        h.modifiers.remove(m)
    return h


def _sm(a, b, t):
    u = np.clip((t - a) / (b - a), 0, 1)
    return u * u * (3 - 2 * u)


def _g(d, s):
    return np.exp(-(d / s) ** 2)


def _seg(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1), t


def anatomy(P, J):
    """The bony, starved anatomy as a displacement along the normal (metres), per vertex."""
    x, y, z = P.T
    ax = np.abs(x)
    n = len(P)
    D = np.zeros(n)
    rng = np.random.default_rng(7)
    neck_z, clav_z, pel_z, jaw_z = J["neck"][2], J["l-clavicle"][2], J["pelvis"][2], J["jaw"][2]
    band = (z > clav_z - 0.3) & (z < clav_z - 0.1) & (ax < 0.05)
    yc = 0.5 * (y[band].min() + y[band].max())
    spine_y = y[band].max()
    front_w = _sm(0.01, -0.02, y - yc)
    back_w = 1 - front_w
    torso = (ax < 0.17) * _sm(pel_z, pel_z + 0.06, z) * (1 - _sm(clav_z - 0.01, clav_z + 0.03, z))
    phi = np.arctan2(ax, -(y - yc)) / np.pi
    xiph_z = clav_z - 0.22
    arch_z = xiph_z - 1.6 * ax ** 1.15                       # the costal arch: a curve, not a V
    rib = np.zeros(n)
    zb = clav_z - 0.05
    for i in range(10):
        amp, wob = 0.8 + 0.35 * rng.random(), 0.004 * rng.standard_normal()
        zr = zb - 0.10 * (1 - phi) ** 1.6 + wob * np.sin(ax * 40 + zb * 90)
        d = z - zr
        rib += amp * (0.0011 * _g(d, 0.0075) - 0.0029 * _g(d + 0.014, 0.0085))
        zb -= 0.026 + 0.0024 * i
    above = _sm(-0.014, 0.014, z - arch_z)
    arch_w = front_w * above + back_w * _sm(pel_z + 0.10, pel_z + 0.16, z)
    pec = front_w * _g(ax - 0.07, 0.05) * _g(z - (clav_z - 0.09), 0.045)
    D += rib * torso * arch_w * _sm(0.014, 0.03, ax) * (1 - 0.6 * pec) * (1 - 0.85 * _sm(0.6, 0.85, phi))
    D += -0.011 * front_w * _g(ax, 0.10) * _sm(pel_z + 0.03, pel_z + 0.10, z) * (1 - above) * torso
    D += 0.0025 * front_w * _g(z - arch_z, 0.009) * torso * (ax < 0.13)
    for s in (1, -1):
        D += 0.005 * _g(np.linalg.norm(P - np.array([s * 0.115, yc - 0.02, pel_z + 0.06]), axis=1), 0.035) * torso
    D += -0.0028 * _g(x, 0.011) * front_w * _sm(xiph_z, xiph_z + 0.04, z) * (1 - _sm(clav_z - 0.03, clav_z, z))
    below_jaw = 1 - _sm(jaw_z - 0.03, jaw_z - 0.005, z)          # neck cords stop under the jaw (no crease on the cheek)
    for s, sd in ((1, "l"), (-1, "r")):
        a = np.array([s * 0.022, J[sd + "-clavicle"][1] - 0.02, clav_z + 0.005])
        b = J[sd + "-shoulder"] + np.array([0, -0.02, 0.03])
        d, t = _seg(P, a, b)
        up = z - (a[2] + t * (b[2] - a[2]))
        D += 0.0045 * _g(d, 0.009) * front_w - 0.007 * _g(up - 0.022, 0.012) * _g(d, 0.035) * front_w * (up > 0)
        ear = J["head"] + np.array([s * 0.055, 0.03, -0.075])
        notch = np.array([s * 0.012, a[1], clav_z + 0.01])
        d2, _ = _seg(P, ear, notch)
        D += (0.0035 * _g(d2, 0.008) - 0.003 * _g(d2 - 0.016, 0.006)) * below_jaw
        D += 0.004 * _g(np.linalg.norm(P - (J[sd + "-elbow"] + np.array([0, 0.025, 0])), axis=1), 0.018)
        D += 0.0045 * _g(np.linalg.norm(P - (J[sd + "-knee"] + np.array([0, -0.035, 0])), axis=1), 0.022)
        d3, _ = _seg(P, J[sd + "-knee"] + np.array([0, -0.03, -0.04]), J[sd + "-ankle"] + np.array([0, -0.025, 0.06]))
        D += 0.0028 * _g(d3, 0.007)
        d4, _ = _seg(P, J[sd + "-scapula"] + np.array([-s * 0.03, 0.03, 0.06]), J[sd + "-scapula"] + np.array([-s * 0.01, 0.035, -0.09]))
        D += 0.004 * _g(d4, 0.009) * back_w
    for i in range(16):
        zz = neck_z - 0.02 - i * 0.032
        if zz < pel_z:
            break
        D += 0.0026 * _g(np.linalg.norm((P - np.array([0, spine_y, zz])) * np.array([1.4, 0.8, 1.0]), axis=1), 0.012) * back_w
    return D


def skin(P, J):
    """Pores, fine creases, blotches, and folds where skin bunches."""
    from mathutils import noise, Vector
    n = len(P)
    D = np.empty(n)
    for i in range(n):
        p = Vector(P[i])
        D[i] = (0.00025 * noise.noise(p * 260.0, noise_basis="PERLIN_ORIGINAL")
                - 0.00045 * min(noise.ridged_multi_fractal(p * 38.0, 0.9, 2.1, 3, 0.0, 2.0, noise_basis="VORONOI_F2F1"), 1.5)
                + 0.0012 * noise.fractal(p * 9.0, 0.6, 2.0, 3, noise_basis="PERLIN_ORIGINAL"))
    for s in ("l", "r"):
        e = J[s + "-elbow"]
        D += -0.0007 * np.maximum(np.sin(np.linalg.norm(P - e, axis=1) * 260.0), 0) * _g(np.linalg.norm(P - (e + np.array([0, -0.02, 0])), axis=1), 0.035)
        k = J[s + "-knee"]
        D += -0.0006 * np.maximum(np.sin(P[:, 2] * 300.0), 0) * _g(np.linalg.norm(P - (k + np.array([0, 0.035, 0])), axis=1), 0.04)
        for f in range(1, 6):
            key = "%s-finger-%d-2" % (s, f)
            if key in J:
                dk = np.linalg.norm(P - J[key], axis=1)
                D += 0.0008 * _g(dk, 0.006) - 0.0004 * np.maximum(np.sin(dk * 900), 0) * _g(dk, 0.01)
    nk = J["neck"] + np.array([0, -0.06, -0.01])
    D += -0.0007 * np.maximum(np.sin(P[:, 2] * 240.0), 0) * _g(np.linalg.norm(P - nk, axis=1), 0.045)
    return D


def sculpt():
    """Wretch_High: Wretch_Body subdivided twice, with the anatomy and skin passes."""
    src = bpy.data.objects["Wretch_Body"]
    old = bpy.data.objects.get("Wretch_High")
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    hi = src.copy()
    hi.data = src.data.copy()
    hi.name = hi.data.name = "Wretch_High"
    bpy.context.scene.collection.objects.link(hi)
    hi.hide_set(False)
    sub = hi.modifiers.new("sub", "SUBSURF")
    sub.levels = sub.render_levels = 2
    bpy.context.view_layer.objects.active = hi
    for o in bpy.context.selected_objects:
        o.select_set(False)
    hi.select_set(True)
    bpy.ops.object.modifier_apply(modifier="sub")
    me = hi.data
    n = len(me.vertices)
    J = {k: np.array(v) for k, v in json.loads(src["joints"]).items()}
    P = np.empty(n * 3)
    me.vertices.foreach_get("co", P)
    P = P.reshape(-1, 3)
    N = np.empty(n * 3)
    me.vertices.foreach_get("normal", N)
    N = N.reshape(-1, 3)
    D = anatomy(P, J) + skin(P, J)
    me.vertices.foreach_set("co", (P + N * D[:, None]).ravel())
    me.update()
    return hi


if __name__ in ("body",):
    body()
if __name__ in ("sculpt",):
    sculpt()
