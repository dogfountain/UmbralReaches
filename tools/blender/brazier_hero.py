"""The checkpoint brazier, art/models/brazier.glb (DressedProps.dress_brazier hangs it on every fire; prop_brazier.py makes the kit
prop from it). 30 Nov, W32 (Luke: "the brazier looks average"; the shipped one was the export hook's 10x cut of a plain build, a
140-face cone on a 10-sided post). Remade to a hero bar within the old envelope, so the game's placements hold (the flame at 1.62 m,
the coals node at 1.18 m, the collider from the bounds):

  Plinth        a carved stone pedestal: a two-step square foot with chamfered edges, a tapering octagonal shaft (a little entasis),
                an astragal ring, a flared capital and a chamfered abacus slab; corners chipped, faces worn (seeded noise); the
                bottom 0.8 m (buried in the zone's ground) a plain prism
  Bowl          a hammered wrought-iron bowl, double walled with a rolled lip, four forged straps down its sides and a band of rivets
  IronRim       a twisted square bar ringing the lip
  IronLeg0..3   forged S-scroll legs of square bar, curled at the foot and under the lip, standing round the plinth
  EmberCoals    a heaped bed of lumpy coals (emissive), filling the bowl to 1.31 m

Node names and materials as before (SM_Brazier > Plinth, Bowl, IronLeg0-3, IronRim, EmberCoals; HeroStone, HeroIron, HeroCoals):
the game paints Plinth and Bowl with the kit's stone and iron. Vertex colour `Col` carries the occlusion (crevices, the bowl's inside,
the foot). 1 BU = 1 m, Z up, the ground at z = 0. Built at its own budget (~4k triangles): reduce_lib.KEEP spares it the 10x cut.

  tools/blender/run_guarded.sh blender -b -P tools/blender/brazier_hero.py [-- --out PATH]
Runs in a live Blender too (scene "BrazierHero").
"""
import bpy
import bmesh
import math
import os
import random
import sys
from mathutils import Vector, Matrix, noise

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = args[args.index("--out") + 1] if "--out" in args else os.path.join(ROOT, "art", "models", "brazier.glb")
V = Vector
R = random.Random(1907)


def lathe(bm, prof, segs, rot=0.0, jit=None, cap0=False, cap1=False):
    """Revolve [(r, z)] round Z. `jit(co, i_ring, k)` -> radial offset. A ring with r <= 0 is a pole. Returns the rings."""
    rings = []
    for i, (r, z) in enumerate(prof):
        if r <= 0.0:
            rings.append([bm.verts.new((0.0, 0.0, z))])
            continue
        ring = []
        for k in range(segs):
            a = math.tau * k / segs + rot
            d = V((math.cos(a), math.sin(a), 0.0))
            rr = r + (jit(V((d.x * r, d.y * r, z)), i, k) if jit else 0.0)
            ring.append(bm.verts.new((d.x * rr, d.y * rr, z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            k2 = (k + 1) % segs
            if len(a) == 1:
                bm.faces.new((a[0], b[k], b[k2]))
            elif len(b) == 1:
                bm.faces.new((a[k], a[k2], b[0]))
            else:
                bm.faces.new((a[k], a[k2], b[k2], b[k]))
    if cap0 and len(rings[0]) > 2:
        bm.faces.new(rings[0][::-1])
    if cap1 and len(rings[-1]) > 2:
        bm.faces.new(rings[-1])
    return rings


def sweep(bm, pts, prof, frame_up=V((0, 0, 1)), twist=0.0, scale=None):
    """Sweep a closed 2D section `prof` [(x, y)] along `pts`; `scale(i)` tapers it; the ends capped."""
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        t = (V(pts[min(i + 1, n - 1)]) - V(pts[max(i - 1, 0)])).normalized()
        side = frame_up.cross(t)
        if side.length < 1e-4:
            side = V((1, 0, 0)).cross(t)
        side.normalize()
        up = t.cross(side).normalized()
        s = scale(i) if scale else 1.0
        tw = twist * i
        ring = []
        for (x, y) in prof:
            xx = x * math.cos(tw) - y * math.sin(tw)
            yy = x * math.sin(tw) + y * math.cos(tw)
            ring.append(bm.verts.new(V(p) + side * xx * s + up * yy * s))
        rings.append(ring)
    m = len(prof)
    for a, b in zip(rings, rings[1:]):
        for k in range(m):
            k2 = (k + 1) % m
            bm.faces.new((a[k], a[k2], b[k2], b[k]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])


def lump(bm, c, r, seed):
    """A coal: an icosphere knocked about (one subdivision, ~80 triangles)."""
    res = bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
    rr = random.Random(seed)
    sx, sy, sz = rr.uniform(0.8, 1.25), rr.uniform(0.8, 1.25), rr.uniform(0.55, 0.85)
    rot = Matrix.Rotation(rr.uniform(0, math.tau), 3, 'Z') @ Matrix.Rotation(rr.uniform(-0.5, 0.5), 3, 'X')
    for v in res["verts"]:
        d = v.co.copy()
        d *= 1.0 + 0.22 * noise.noise(d * 2.3 + V((seed, seed * 0.3, 0)))
        v.co = V(c) + rot @ V((d.x * sx, d.y * sy, d.z * sz)) * r


# --- the parts -----------------------------------------------------------------------------------------------------------
def plinth(bm):
    def wear(co, i, k):
        return 0.004 * noise.noise(co * 9.0) + 0.002 * noise.noise(co * 31.0)

    # the buried prism (never seen: the zone's ground covers it)
    lathe(bm, [(0.44, -0.8), (0.44, 0.0)], 8, math.pi / 8, cap0=True, cap1=True)
    # the foot: two square steps, chamfered (a corner of a 4-segment lathe is the square's corner: r = half-diagonal)
    hd = 0.5 * math.sqrt(2.0)
    c = 0.018
    lathe(bm, [(0.95 * hd, 0.0), (0.95 * hd, 0.12 - c), (0.95 * hd - c * 1.4, 0.12), (0.8 * hd + c, 0.12),
               (0.8 * hd, 0.12 + c * 0.7), (0.8 * hd, 0.23 - c), (0.8 * hd - c * 1.4, 0.23), (0.0, 0.23)], 4, math.pi / 4, jit=wear, cap0=True, cap1=True)
    # the shaft: an octagon tapering 0.33 -> 0.285 with a little entasis, chamfered at both ends, then the astragal ring
    prof = [(0.345, 0.23), (0.335, 0.245)]
    for j in range(7):
        t = j / 6.0
        prof.append((0.33 - 0.045 * t + 0.012 * math.sin(t * math.pi), 0.26 + 0.52 * t))
    prof += [(0.29, 0.785), (0.305, 0.79), (0.318, 0.80), (0.318, 0.815), (0.305, 0.825), (0.295, 0.83)]
    lathe(bm, prof, 8, math.pi / 8, jit=wear, cap0=True, cap1=True)
    # the capital: an echinus flaring to the abacus, the abacus a chamfered square slab
    lathe(bm, [(0.295, 0.83), (0.31, 0.85), (0.35, 0.88), (0.41, 0.905), (0.44, 0.915)], 8, math.pi / 8, jit=wear, cap0=True, cap1=True)
    lathe(bm, [(0.44, 0.915), (0.64 * hd, 0.915), (0.66 * hd, 0.925), (0.66 * hd, 0.948), (0.64 * hd, 0.956), (0.0, 0.956)], 4,
          math.pi / 4, jit=wear)
    # chips: a few of the foot's and the abacus's corners knocked in
    for v in bm.verts:
        if (abs(v.co.z - 0.12) < 0.02 or abs(v.co.z - 0.94) < 0.02) and v.co.xy.length > 0.6 and R.random() < 0.35:
            v.co.x *= 0.955
            v.co.y *= 0.955
            v.co.z -= 0.012


def bowl(bm):
    def hammer(co, i, k):
        return 0.0045 * noise.noise(co * 14.0) if 1 <= i <= 6 else 0.0
    # outer wall up to the rolled lip, back down the inner wall to the floor (a double wall: thick at the lip)
    prof = [(0.0, 0.955), (0.16, 0.958), (0.3, 0.99), (0.43, 1.045), (0.54, 1.115), (0.62, 1.2), (0.675, 1.285), (0.7, 1.345),
            (0.716, 1.372), (0.712, 1.392), (0.695, 1.4), (0.676, 1.39), (0.668, 1.368), (0.645, 1.33), (0.59, 1.25), (0.5, 1.165),
            (0.38, 1.1), (0.22, 1.06), (0.0, 1.05)]
    rings = lathe(bm, prof, 28, 0.0, jit=hammer)
    # four forged straps down the outside, and a band of rivets
    for s in range(4):
        a = math.pi / 4 + s * math.pi / 2
        d = V((math.cos(a), math.sin(a), 0.0))
        pts = []
        for (r, z) in prof[2:8]:
            pts.append(d * (r + 0.006) + V((0, 0, z)))
        tang = V((-d.y, d.x, 0.0))
        sweep(bm, pts, [(-0.028, -0.004), (0.028, -0.004), (0.026, 0.006), (-0.026, 0.006)], frame_up=tang)
    for k in range(14):
        a = math.tau * k / 14 + 0.11
        d = V((math.cos(a), math.sin(a), 0.0))
        base = d * 0.628 + V((0, 0, 1.21))
        nrm = (d * 0.86 + V((0, 0, -0.5))).normalized()
        q = Matrix.Identity(3)
        z = nrm
        x = V((0, 0, 1)).cross(z).normalized()
        y = z.cross(x)
        q = Matrix((x, y, z)).transposed()
        r0 = lathe(bm, [(0.013, 0.0), (0.011, 0.005), (0.006, 0.009), (0.0, 0.01)], 6)
        for ring in r0:
            for v in ring:
                v.co = base + q @ v.co


def rim(bm):
    # a twisted square bar: a 4-sided section turning round the ring, 40 steps
    n = 40
    pts = []
    for i in range(n + 1):
        a = math.tau * i / n
        pts.append(V((math.cos(a) * 0.706, math.sin(a) * 0.706, 1.383)))
    sweep(bm, pts, [(-0.017, -0.017), (0.017, -0.017), (0.017, 0.017), (-0.017, 0.017)], twist=math.pi / 5)


def leg(bm, a):
    """A forged leg of square bar in the vertical plane at angle `a`: a curled foot, a long S up the plinth, a scroll under the lip."""
    d = V((math.cos(a), math.sin(a), 0.0))
    path = []
    for j in range(9):                          # the foot's curl: a spiral turning in, on the ground
        t = j / 8.0
        ang = math.pi * 1.6 * (1.0 - t) - 0.3
        rad = 0.07 * (1.0 - 0.55 * t)
        path.append((0.7 + math.cos(ang) * rad, 0.075 + math.sin(ang) * rad))
    path = path[::-1]
    # up the plinth's corner and in under the bowl, meeting its wall at 1.2 m (the bowl sits in the four legs' cradle)
    path += [(0.64, 0.05), (0.6, 0.12), (0.57, 0.3), (0.55, 0.52), (0.53, 0.74), (0.52, 0.92), (0.53, 1.04), (0.57, 1.13), (0.625, 1.205)]
    for j in range(9):                          # the upper scroll: out over the lip, curling down and back
        t = j / 8.0
        ang = math.pi * (1.0 - 1.6 * t)
        rad = 0.07 * (1.0 - 0.55 * t)
        path.append((0.735 + math.cos(ang) * rad, 1.25 + math.sin(ang) * rad))
    pts = [d * r + V((0, 0, z)) for (r, z) in path]
    side = V((-d.y, d.x, 0.0))
    n = len(pts)
    sweep(bm, pts, [(-0.016, -0.016), (0.016, -0.016), (0.016, 0.016), (-0.016, 0.016)], frame_up=side,
          scale=lambda i: 0.65 + 0.35 * math.sin(math.pi * min(1.0, i / (n - 1) * 1.15)) if i < n - 1 else 0.6)
    # a collar where the leg meets the bowl's strap
    c = d * 0.6 + V((0, 0, 1.18))
    lathe_pts = [(0.024, -0.02), (0.024, 0.02)]
    r0 = lathe(bm, lathe_pts, 8, cap0=True, cap1=True)
    t = (pts[n - 9] - pts[n - 11]).normalized()
    x = side
    y = t.cross(x).normalized()
    q = Matrix((x, y, t)).transposed()
    for ring in r0:
        for v in ring:
            v.co = c + q @ v.co


def coals(bm):
    def rough(co, i, k):
        return 0.02 * noise.noise(co * 6.0)
    lathe(bm, [(0.6, 1.17), (0.48, 1.235), (0.3, 1.27), (0.12, 1.285), (0.0, 1.29)], 18, jit=rough)
    for i in range(13):
        a = R.uniform(0, math.tau)
        rr = math.sqrt(R.random()) * 0.42
        z = 1.29 - 0.18 * (rr / 0.6) ** 2
        lump(bm, (math.cos(a) * rr, math.sin(a) * rr, z), R.uniform(0.05, 0.085), 100 + i)


# --- materials, tone, export ----------------------------------------------------------------------------------------------
def material(name, base, metal, rough, emit=None, strength=0.0):
    m = bpy.data.materials.get(name)
    if m is None or m.library is not None:
        m = bpy.data.materials.new(name)
    m.use_nodes = True
    p = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    p.inputs["Base Color"].default_value = (*base, 1.0)
    p.inputs["Metallic"].default_value = metal
    p.inputs["Roughness"].default_value = rough
    if emit:
        p.inputs["Emission Color"].default_value = (*emit, 1.0)
        p.inputs["Emission Strength"].default_value = strength
    return m


def finish(name, bm, mat, sc, parent, ao):
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])      # (every shell is closed: the plinth's pieces are capped solids)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.normal_update()
    uv = bm.loops.layers.uv.new("UVMap")
    col = bm.loops.layers.color.new("Col")
    for f in bm.faces:
        f.smooth = True
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for l in f.loops:
            co = l.vert.co
            l[uv].uv = ((co.y, co.z) if ax == 0 else (co.x, co.z) if ax == 1 else (co.x, co.y))
            k = ao(co, l.vert.normal)
            l[col] = (k, k, k, 1.0)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    if me.color_attributes:                     # the built layer as COLOR_0 (unset, the export wrote a white COLOR_0 first)
        me.color_attributes.active_color = me.color_attributes[0]
        me.color_attributes.render_color_index = 0
    bm.free()
    me.materials.append(mat)
    if hasattr(me, "set_sharp_from_angle"):
        me.set_sharp_from_angle(angle=math.radians(38.0))
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    ob.parent = parent
    return ob


def ao_stone(co, n):
    return max(0.45, min(1.0, 0.62 + 0.38 * min(1.0, co.z / 0.25) * (0.75 + 0.25 * n.z))) if co.z > -0.05 else 0.45


def ao_iron(co, n):
    inside = 0.55 if (co.xy.length < 0.66 and co.z > 1.05 and n.z > 0.2) else 1.0
    return max(0.4, min(1.0, (0.7 + 0.3 * (n.z * 0.5 + 0.5)) * inside))


def main():
    sc = bpy.data.scenes.get("BrazierHero") or bpy.data.scenes.new("BrazierHero")
    if bpy.context.window:
        bpy.context.window.scene = sc
    for o in list(sc.objects):
        bpy.data.objects.remove(o)
    stone = material("HeroStone", (0.34, 0.32, 0.29), 0.0, 0.88)
    iron = material("HeroIron", (0.055, 0.05, 0.047), 0.85, 0.58)
    coal = material("HeroCoals", (0.08, 0.03, 0.015), 0.0, 0.9, (1.0, 0.32, 0.06), 3.5)
    root = bpy.data.objects.new("SM_Brazier", None)
    sc.collection.objects.link(root)
    objs = []
    for name, fn, mat, ao in (("Plinth", plinth, stone, ao_stone), ("Bowl", bowl, iron, ao_iron), ("IronRim", rim, iron, ao_iron),
                              ("EmberCoals", coals, coal, lambda co, n: 1.0)):
        bm = bmesh.new()
        fn(bm)
        objs.append(finish(name, bm, mat, sc, root, ao))
    for i in range(4):
        bm = bmesh.new()
        leg(bm, math.pi / 4 + i * math.pi / 2)
        objs.append(finish("IronLeg%d" % i, bm, iron, sc, root, ao_iron))
    for o in sc.objects:
        o.select_set(o in objs or o == root)
    with bpy.context.temp_override(scene=sc):
        bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, use_active_scene=True, export_apply=True,
                                  export_yup=True, export_materials='EXPORT', export_image_format='NONE', export_normals=True,
                                  export_texcoords=True, export_vertex_color='ACTIVE')
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs}
    print("BRAZIER_HERO", OUT, sum(tris.values()), tris)
    return {"out": OUT, "total": sum(tris.values()), "tris": tris}


result = main()
