"""Family 6 of the model check's Job 2 (1 Dec): the wonder kit's secondary forms (core/world/realm/wonders/r39/wonder_dress.gd,
roadside_tableaux.gd, hollow_king.gd) that were kit boxes and prisms, modelled as unit pieces the kit places per segment
(WK.prop_xf, one MultiMesh per part): the transform's basis carries the segment's length and thickness.

  props/chain_link.glb      one forged oval link, 1 m long on +z, 0.8 wide on x (the kit scales it to its link)
  props/rope_seg.glb        one lay (turn) of a three-strand rope, 3.5 m on +z, 1 m thick (scaled to the line's thickness)
  props/banner_cloth.glb    a linen banner 1 x 1 (along +x, hanging down -y from y 0), folds, a woven band, a torn hem, a back face
  props/carved_block.glb    a band block, 1 m cube about its centre, a sunk roundel on its face (-z... both faces) and a chamfered rim
  props/root_knot.glb       a knot of root and ivy on a hanging strand, ~0.3 m
  props/ox_skull.glb        an ox's skull with its horn cores, lying (0.6 m long)
  props/bracket_fungus.glb  a shelf of bracket fungus, 1 m wide (scaled), on its back edge at z 0

  UMBRAL_REDUCE=0 tools/blender/run.sh wonder_secondaries.py [-- --only chain,rope]
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import prop_lib as P  # noqa: E402
import quad_sdf as Q  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from prop_lib import V, rotz, rotx, roty  # noqa: E402

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []


def G(x, y, z):
    return V((x, -z, y))


def chain_link():
    ir = P.Part(301)
    # an oval of round bar: two straights and two half-rounds, the bar 0.18 of the link's width (scaled with it)
    pts = []
    n = 14
    for k in range(n + 1):
        t = k / n * math.tau
        x = 0.31 * math.cos(t)
        z = 0.38 * math.sin(t) + (0.12 if math.sin(t) > 0 else -0.12)
        pts.append((G(x, 0.0, z), 0.085, 0.085))
    ir.tube("iron", pts, 5, cap0=False, cap1=False)
    return [("ChainLink", ir)]


def rope_seg():
    """One lay of a three-strand rope (1 Dec, section 3 of the model fix list: the 0.75-turn four-sided strands read as a
    crumpled ball of ribbons, then a stretched 6-turn screw thread with knife-edge strands). 1 m across, one full turn over
    3.5 m on +z (a real rope's lay, ~3.5 diameters a turn): wonder_dress.rope() lays it end to end, scaled near uniformly
    (thick, thick, ~thick), so each unit is one turn and every join meets its strands at the same phase. Each strand round,
    9 sides, a little flattened where it presses on the other two; their overlap closes the core (nothing seen through);
    each strand's end a flat round cap, inside the next unit's start."""
    cl = P.Part(311)
    bm = cl.bm("cloth")
    L, per, sides, R0, r = 3.5, 12, 9, 0.215, 0.285
    for s in range(3):
        rings = []
        for k in range(per + 1):
            t = k / per
            a = s * math.tau / 3 + t * math.tau
            ring = []
            for j in range(sides):
                b = math.tau * j / sides
                rad = r * (1.0 - 0.12 * max(0.0, -math.cos(b)) ** 2)       # (b = pi faces the rope's axis: pressed flatter)
                cx, cy = math.cos(a), math.sin(a)
                dx, dy = cx * math.cos(b) - cy * math.sin(b), cx * math.sin(b) + cy * math.cos(b)
                ring.append(bm.verts.new(G(cx * R0 + dx * rad, cy * R0 + dy * rad, L * t)))
            rings.append(ring)
        for A, B in zip(rings, rings[1:]):
            for j in range(sides):
                j2 = (j + 1) % sides
                bm.faces.new([A[j], A[j2], B[j2], B[j]])
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    return [("Rope", cl)]


def banner():
    cl = P.Part(321)
    cols, rows = 10, 12
    grid = []
    for r in range(rows + 1):
        v = r / rows
        for c in range(cols + 1):
            u = c / cols
            x = u
            y = -v * (0.92 + 0.1 * (0.5 + 0.5 * math.sin(u * 9.0 + 1.3)) * (1.0 if r == rows else v))
            z = 0.035 * math.sin(u * math.pi * 3.0 + v * 1.4) * v + 0.015 * math.sin(v * 7.0)
            if r == rows:                                                                                  # the torn hem
                y += 0.05 * math.sin(u * 23.0) - 0.03 * (u > 0.8)
            grid.append(G(x, y, z))
    cl.sheet("cloth", grid, cols, rows, thick=0.008)
    ir = P.Part(322)
    for c in range(cols):                                                                                  # the woven band, on both faces
        u0, u1 = c / cols, (c + 1) / cols
        for zf in (1.0, -1.0):
            ir.box("cloth", G((u0 + u1) * 0.5, -0.23, (0.035 * math.sin((u0 + u1) * 0.5 * math.pi * 3.0 + 0.3) * 0.23 + 0.006 * zf)),
                   (u1 - u0 + 0.004, 0.003, 0.06))
    return [("Banner", cl), ("BannerBand", ir)]


def carved_block():
    st = P.Part(331)
    st.stone("hewn", G(0, 0, 0), (1.0, 1.0, 1.0), bevel=0.06, chip=0.02, seg=2)
    # a raised roundel on each long face (front and back): a ring and a boss
    for zf in (-1.0, 1.0):
        m = rotx(math.pi / 2 * zf)
        st.lathe("hewn", [(0.34, 0.0), (0.34, 0.04), (0.28, 0.06), (0.22, 0.04), (0.12, 0.04), (0.08, 0.09), (0.0, 0.1)], 16,
                 at=G(0, 0, 0.5 * zf), m=m)
    return [("Carved", st)]


def sdf_tube(F, pts, k, flat=1.0):
    """A chain of round cones through pts (x, y, z, r), the game's frame (as ossuary_bones.tube)."""
    for (a, b) in zip(pts, pts[1:]):
        d = [b[i] - a[i] for i in range(3)]
        n = (-d[2], 0.0, d[0]) if abs(d[0]) + abs(d[2]) > 1e-6 else (1.0, 0.0, 0.0)
        F.add(Q.RoundCone(a[:3], b[:3], a[3], b[3], flat, n), k)


DARK = {}      # rel -> fn(game-frame points Nx3) -> darkness 0..1 (sockets, the folds of a knot), applied over prop_lib's tone


def sdf_part(part, st, F, voxel, ntris):
    """Mesh a signed-distance field (game frame) with surface nets, voxel-remesh it watertight, collapse it to about `ntris`
    and merge it into `part`'s `st` set (Blender frame)."""
    Pg, quads = Q.mesh(F, voxel=voxel, relax=3, log=lambda *a: None)
    me = bpy.data.meshes.new("_sdf")
    me.from_pydata([(float(x), float(-z), float(y)) for x, y, z in Pg], [], [tuple(int(i) for i in f) for f in quads])
    me.update()
    ob = bpy.data.objects.new("_sdf", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    md = ob.modifiers.new("vox", 'REMESH')
    md.mode, md.voxel_size = 'VOXEL', voxel * 0.8
    bpy.ops.object.modifier_apply(modifier="vox")
    md = ob.modifiers.new("dec", 'DECIMATE')
    md.ratio = min(1.0, ntris / max(1, sum(len(p.vertices) - 2 for p in ob.data.polygons)))
    md.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier="dec")
    md = None
    part.bm(st).from_mesh(ob.data)
    on, mn = ob.name, me.name
    ob = me = None
    bpy.data.objects.remove(bpy.data.objects[on], do_unlink=True)
    P.drop_mesh(mn)


def knot_field():
    """A gnarl ~0.3 m on a hanging strand (the strand runs down through it on y): three roots twisted round each other into
    a swelling, two burrs, rootlets curling out and down to fine tips."""
    F = Q.Field()
    F.add(Q.Ell((0.0, 0.0, 0.0), (0.055, 0.09, 0.05)), 0.03)
    for s in range(3):
        pts = []
        for k in range(9):
            t = k / 8.0
            a = s * math.tau / 3 + t * math.pi * 1.6
            rr = 0.045 * math.sin(math.pi * t) + 0.012
            pts.append((math.cos(a) * rr, 0.15 - 0.3 * t, math.sin(a) * rr, 0.02 + 0.016 * math.sin(math.pi * t)))
        sdf_tube(F, pts, 0.012)
    F.add(Q.Ell((0.05, 0.03, 0.02), (0.035, 0.04, 0.03)), 0.015)                                      # the burrs
    F.add(Q.Ell((-0.035, -0.06, -0.04), (0.03, 0.035, 0.03)), 0.015)
    for k, (a, l, drop) in enumerate(((0.3, 0.2, 0.1), (2.2, 0.16, 0.14), (3.9, 0.22, 0.08), (5.2, 0.13, 0.16))):
        pts = []
        for i in range(6):
            t = i / 5.0
            aa = a + 0.6 * t
            rad = 0.04 + l * t
            pts.append((math.cos(aa) * rad, 0.04 - 0.027 * k - drop * t * t - 0.04 * t, math.sin(aa) * rad, 0.017 * (1.0 - t) + 0.003))
        sdf_tube(F, pts, 0.01)
    return F


def root_knot():
    tm = P.Part(341)
    F = knot_field()
    sdf_part(tm, "timber", F, 0.003, 1600)
    # the clefts between the twisted roots darker: how far a point sits inside the knot's smooth hull
    DARK["props/root_knot.glb"] = lambda Pg: np.clip(occl(F, Pg, (0.006, 0.014, 0.03)), 0, 0.7)
    return [("RootKnot", tm)]


def occl(F, Pg, steps):
    """Occlusion along the outward normal estimate: how much the field closes back in a few steps out (creases, sockets)."""
    e = 0.002
    gx = np.stack([F.eval_culled(Pg + np.array(d, dtype=np.float32)) for d in ((e, 0, 0), (0, e, 0), (0, 0, e))], 1)
    N = gx - F.eval_culled(Pg)[:, None]
    N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    o = np.zeros(len(Pg), dtype=np.float32)
    for dd in steps:
        o += np.clip((dd - F.eval_culled((Pg + N * dd).astype(np.float32))) / dd, 0.0, 1.0) / len(steps)
    return o


def ox_field(carve=True):
    """An ox's skull lying on its cheek teeth (no mandible), the muzzle to +z, the poll at z -0.3, the horn cores out and
    forward: the flat frontal plate, the intercornual ridge, the tubular orbits set out at the sides, the long nasals and
    premaxilla, the cheek-tooth rows, the occiput and its condyles. carve=False: the hull without the sockets."""
    F = Q.Field()
    F.add(Q.Ell((0, 0.165, -0.13), (0.1, 0.055, 0.14)), 0.03)                       # the frontal: a broad flat plate
    F.add(Q.Ell((0, 0.17, -0.25), (0.105, 0.06, 0.055)), 0.03)                      # the poll
    sdf_tube(F, [(-0.12, 0.2, -0.275, 0.032), (0, 0.215, -0.29, 0.034), (0.12, 0.2, -0.275, 0.032)], 0.03)   # intercornual ridge
    F.add(Q.Ell((0, 0.11, -0.25), (0.085, 0.075, 0.06)), 0.03)                      # the braincase
    F.add(Q.Ell((0, 0.11, -0.3), (0.07, 0.065, 0.03)), 0.02)                        # the occiput
    for s in (-1.0, 1.0):
        F.add(Q.Ell((s * 0.03, 0.085, -0.32), (0.018, 0.022, 0.014)), 0.01)         # the condyles
    F.add(Q.Ell((0, 0.145, 0.0), (0.078, 0.068, 0.1)), 0.04)                        # the face, narrowing and dropping to the muzzle
    F.add(Q.Ell((0, 0.128, 0.12), (0.062, 0.055, 0.1)), 0.035)
    F.add(Q.Ell((0, 0.108, 0.22), (0.046, 0.042, 0.075)), 0.03)                     # the nasals over the muzzle
    F.add(Q.Ell((0, 0.062, 0.275), (0.042, 0.024, 0.04)), 0.02)                     # the premaxilla's pad
    for s in (-1.0, 1.0):
        sdf_tube(F, [(s * 0.035, 0.08, 0.17, 0.02), (s * 0.03, 0.065, 0.28, 0.016)], 0.02)                    # the premaxilla's arms
        sdf_tube(F, [(s * 0.062, 0.075, -0.07, 0.034), (s * 0.058, 0.07, 0.06, 0.03), (s * 0.042, 0.078, 0.17, 0.02)], 0.03)   # maxilla
        F.add(Q.Ell((s * 0.1, 0.155, -0.075), (0.05, 0.05, 0.05)), 0.035)          # the orbit's rim, set out at the side
        sdf_tube(F, [(s * 0.1, 0.11, -0.06, 0.017), (s * 0.095, 0.1, -0.14, 0.014), (s * 0.08, 0.105, -0.2, 0.013)], 0.015)  # zygoma
        F.add(Q.Ell((s * 0.07, 0.1, 0.03), (0.02, 0.02, 0.03)), 0.015)             # the facial tuber
        sdf_tube(F, [(s * 0.1, 0.2, -0.27, 0.046), (s * 0.18, 0.22, -0.285, 0.04), (s * 0.25, 0.25, -0.245, 0.032),
                     (s * 0.295, 0.29, -0.17, 0.023), (s * 0.31, 0.33, -0.1, 0.013), (s * 0.305, 0.35, -0.065, 0.004)], 0.025)
        if carve:
            for i in range(6):                                                        # the cheek teeth
                F.add(Q.Box((s * 0.058 - s * 0.003 * i, 0.03 + 0.003 * i, -0.06 + 0.032 * i), (0.016, 0.02, 0.014), 0.004), 0.003)
    if not carve:
        for s in (-1.0, 1.0):
            F.add(Q.Ell((s * 0.05, 0.04, 0.025), (0.02, 0.02, 0.1)), 0.01)
        return F
    for s in (-1.0, 1.0):
        F.sub(Q.Ell((s * 0.132, 0.158, -0.062), (0.032, 0.034, 0.034)), 0.006)        # the orbits: deep, out to the side
        F.sub(Q.Ell((s * 0.095, 0.15, -0.2), (0.025, 0.03, 0.04)), 0.01)            # the temporal fossa
        F.sub(Q.Ell((s * 0.03, 0.155, -0.02), (0.012, 0.01, 0.03)), 0.006)          # the supraorbital grooves
    F.sub(Q.Ell((0, 0.1, 0.275), (0.026, 0.03, 0.055)), 0.006)                         # the nasal opening
    F.sub(Q.Ell((0, 0.095, -0.335), (0.02, 0.022, 0.03)), 0.004)                     # the foramen magnum
    F.sub(Q.Ell((0, 0.04, 0.04), (0.03, 0.03, 0.12)), 0.01)                        # the palate between the rows
    return F


def ox_skull():
    dt = P.Part(351)
    F = ox_field()
    sdf_part(dt, "daub", F, 0.004, 2600)
    hull = ox_field(carve=False)
    # the sockets near black (depth under the uncarved hull), the creases shaded
    DARK["props/ox_skull.glb"] = lambda Pg: np.clip(np.maximum(np.clip(-hull.eval_culled(Pg) / 0.012, 0, 1) * 0.92,
                                                               0.6 * occl(F, Pg, (0.005, 0.012, 0.025))), 0, 0.95)
    return [("OxSkull", dt)]


def bracket_fungus():
    dt = P.Part(361)
    for i, (x, y, w) in enumerate(((0.0, 0.0, 1.0), (-0.2, -0.12, 0.6), (0.25, 0.1, 0.5))):
        prof = [(0.0, 0.0), (w * 0.5, 0.0), (w * 0.48, 0.02), (w * 0.3, 0.05), (0.0, 0.06)]
        # a half-disc shelf: lathe a half and close it against the trunk
        bm = dt.bm("daub")
        n = 10
        rings = []
        for r, z in prof:
            rings.append([bm.verts.new(G(x + math.cos(math.pi * k / n) * r, y + z - 0.03, -math.sin(math.pi * k / n) * r * 0.7))
                          for k in range(n + 1)])
        for A, B in zip(rings, rings[1:]):
            for k in range(n):
                bm.faces.new([A[k], A[k + 1], B[k + 1], B[k]])
        for A in (rings[0], rings[-1]):
            pass
        back = [rings[j][0] for j in range(len(rings))] + [rings[j][n] for j in reversed(range(len(rings)))]
        bm.faces.new(back)
    return [("Bracket", dt)]


REG = {"chain": ("props/chain_link.glb", chain_link), "rope": ("props/rope_seg.glb", rope_seg),
       "banner": ("props/banner_cloth.glb", banner), "carved": ("props/carved_block.glb", carved_block),
       "knot": ("props/root_knot.glb", root_knot), "ox": ("props/ox_skull.glb", ox_skull),
       "fungus": ("props/bracket_fungus.glb", bracket_fungus)}


def main():
    out = {}
    sc = P.scene("WonderSecondaries")
    for k, (rel, fn) in REG.items():
        if ONLY and k not in ONLY:
            continue
        parts = dict(fn())
        out[k] = P.export(rel, parts, sc=sc, tile=0.6) if rel not in DARK else export_dark(rel, parts, sc, DARK[rel])
    return out


def export_dark(rel, parts, sc, dark):
    """P.export (copied: prop_lib stays as it is) with the built tone multiplied down by `dark` (game-frame points)."""
    P.clear_objects(sc)
    objs = []
    for nm, p in parts.items():
        objs += P.finish(nm, p, sc, 0.6)
    for o in objs:
        me = o.data
        for pg in me.polygons:               # (a sculpt: smooth, whatever its set; the timber set draws faceted otherwise)
            pg.use_smooth = True
        ca = me.color_attributes["Col"]
        co = np.array([me.vertices[lp.vertex_index].co[:] for lp in me.loops], dtype=np.float32)
        d = dark(np.stack([co[:, 0], co[:, 2], -co[:, 1]], 1).astype(np.float32))
        for i, k in enumerate(d):
            c = ca.data[i].color
            f = (1.0 - float(k)) ** 2 * 0.97 + 0.03
            ca.data[i].color = (c[0] * f, c[1] * f, c[2] * f, 1.0)
    for o in sc.objects:
        o.select_set(o in objs)
    path = os.path.join(P.MODELS, rel)
    with bpy.context.temp_override(scene=sc):
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, use_active_scene=True, export_apply=True,
                                  export_yup=True, export_materials='EXPORT', export_image_format='NONE', export_normals=True,
                                  export_texcoords=True, export_vertex_color='ACTIVE')
    tris = sum(len(pg.vertices) - 2 for o in objs for pg in o.data.polygons)
    print("PROP_LIB %-40s %6d tris  %s" % (rel, tris, [o.name for o in objs]))
    return tris


result = main()
