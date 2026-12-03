"""Shared pieces of the Blender flora pipeline (docs/world_aaa/flora_blender.md).

Every flora model in the game (trees, bushes, grass, reeds, heather, ferns) is authored by the stage scripts next to this file and
exported as GLB into art/models/flora/; textures go to art/textures/flora/, .blend sources to art/blender/flora/ (gdignored).
Run every stage through the memory guard, one stage per Blender process:
    tools/blender/run_guarded.sh blender -b --python tools/blender/flora/flora_tree.py -- --id oak_0 --stage build

Coordinates: Blender Z-up, 1 BU = 1 m; the glTF export turns it to Godot's Y-up (x, z, -y).

THE CHANNELS (what the game's flora shaders read; core/weather/wind.gdshaderinc, core/world/realm/flora/*.gdshader):
    UV     (TEXCOORD_0)  bark: tiling bark UV (u round the stem in whole tiles, v metres / tile along it); cards: atlas UV
    UV2    (TEXCOORD_1)  x = sway weight (bark and leaves: 0 on the trunk -> 1 at the twig tips, the branch's own bend;
                         grass: the blade's stiffness gradient, 0 at the root -> 1 at the tip), y = phase 0..1 (per primary
                         branch for a tree, per blade for grass): leaves carry the weight and phase of the twig they grow on,
                         so a leaf never leaves its branch
    CUSTOM0 (TEXCOORD_2 + TEXCOORD_3, RGBA float)
                         bark:   r = ambient occlusion (crotches, the root flare, the underside), g = moss (up-facing, the
                                 base), b = branch level / 3 (0 trunk, 0.33 limb, 0.67 branch, 1 twig), a = 0
                         leaves: r = the card's own flutter weight (0 at its pivot, where it is held -> 1 at its free end),
                                 g = the card's flutter phase, b = crown occlusion (0 deep inside the crown -> 1 on its skin),
                                 a = 1 for a leaf card, 0 for the impostor
                         ground: r = clump occlusion (0 at the root of the clump -> 1 at the tips), g = tip tint mix,
                                 b = glow (emission share: ember tips, wisp seed heads), a = 0
    COLOR  (COLOR_0)     the colour variation of the piece (a leaf card's or blade's own tint), multiplied in Godot by the
                         MultiMesh instance colour (the region palette): never data
Blender writes UV v as 1 - v on export, so data layers are stored as (a, 1 - b) here and arrive as (a, b) in Godot.
"""
import math
import os
import random
import sys

import bpy
import bmesh  # noqa: F401  (stage scripts use it through this module)
import numpy as np
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
TEX = os.path.join(ROOT, "art", "textures", "flora")
MODELS = os.path.join(ROOT, "art", "models", "flora")
BLEND = os.path.join(ROOT, "art", "blender", "flora")
CELLS = os.path.join(BLEND, "cells")                     # atlas cell renders before assembly (gdignored with art/blender)
REVIEW = os.environ.get("FLORA_REVIEW", os.path.join(BLEND, "review"))

for d in (TEX, MODELS, BLEND, CELLS, REVIEW):
    os.makedirs(d, exist_ok=True)


def args():
    """--key value pairs after '--' as a dict (flags without a value are True)."""
    out = {}
    if "--" in sys.argv:
        a = sys.argv[sys.argv.index("--") + 1:]
        i = 0
        while i < len(a):
            if a[i].startswith("--"):
                k = a[i][2:]
                if i + 1 < len(a) and not a[i + 1].startswith("--"):
                    out[k] = a[i + 1]
                    i += 2
                    continue
                out[k] = True
            i += 1
    return out


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    return sc


def cycles(samples=32, denoise=False):
    sc = bpy.context.scene
    try:
        sc.render.engine = "CYCLES"
    except TypeError:
        pass
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = denoise
    sc.cycles.use_adaptive_sampling = False
    sc.render.threads_mode = "FIXED"
    sc.render.threads = max(2, min(8, (os.cpu_count() or 8) - 2))
    return sc


def view(sc, name):
    """Set the view transform by name (the enum is dynamic, from the OCIO config: its bl_rna items list is empty, so assign and
    fall back). "Raw" for data passes (no display curve on normals, masks, linear albedo), "AgX" for the review renders."""
    for nm in (name, "Standard"):
        try:
            sc.view_settings.view_transform = nm
            break
        except TypeError:
            continue
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0
    sc.view_settings.gamma = 1.0
    print("FLORA view", sc.view_settings.view_transform)


# --- small maths ---------------------------------------------------------------------------------------------------

def lerp(a, b, t):
    return a + (b - a) * t


def clamp(x, a=0.0, b=1.0):
    return a if x < a else b if x > b else x


def smooth(a, b, x):
    t = clamp((x - a) / (b - a)) if b != a else (1.0 if x >= b else 0.0)
    return t * t * (3.0 - 2.0 * t)


def n3(p, scale=1.0, seed=0.0):
    """Perlin noise in -1..1 (mathutils, C speed)."""
    return noise.noise(Vector((p[0] * scale + seed * 17.3, p[1] * scale - seed * 9.1, p[2] * scale + seed * 3.7)))


def fbm3(p, scale=1.0, seed=0.0, octaves=3):
    v = 0.0
    a = 0.5
    s = scale
    for _ in range(octaves):
        v += a * n3(p, s, seed)
        a *= 0.5
        s *= 2.03
    return v


def hcol(c, k):
    return (c[0] * k, c[1] * k, c[2] * k)


def mixc(a, b, t):
    return (lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t))


def ortho_frame(t):
    """Two unit vectors perpendicular to t and to each other."""
    t = Vector(t).normalized()
    r = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
    a = t.cross(r).normalized()
    return a, t.cross(a).normalized()


# --- the mesh builder ----------------------------------------------------------------------------------------------

class MB:
    """Faces with per-corner data: the atlas / bark UV, the sway layer (UV2), CUSTOM0 (two UV layers), colour, normal."""

    def __init__(self):
        self.v = []
        self.f = []
        self.uv = []          # per corner (u, v), Blender convention
        self.w = []           # per corner (weight, phase)            -> UV2
        self.c0 = []          # per corner (r, g, b, a)               -> CUSTOM0
        self.col = []         # per corner (r, g, b)
        self.nrm = []         # per corner Vector or None (None: the face normal)

    def vert(self, p):
        self.v.append(tuple(p))
        return len(self.v) - 1

    def face(self, idx, uv, w, c0, col, nrm=None):
        self.f.append(tuple(idx))
        self.uv.extend(uv)
        self.w.extend(w)
        self.c0.extend(c0)
        self.col.extend(col)
        self.nrm.extend(nrm if nrm is not None else [None] * len(idx))

    def tris(self):
        return sum(len(f) - 2 for f in self.f)

    def merge(self, other):
        o = len(self.v)
        self.v.extend(other.v)
        self.f.extend(tuple(i + o for i in f) for f in other.f)
        self.uv.extend(other.uv)
        self.w.extend(other.w)
        self.c0.extend(other.c0)
        self.col.extend(other.col)
        self.nrm.extend(other.nrm)

    def build(self, name, mat=None, coll=None):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        me.update(calc_edges=True)
        n = len(me.loops)
        assert n == len(self.uv), (name, n, len(self.uv))
        for nm in ("UVMap", "UV2", "C0a", "C0b"):
            me.uv_layers.new(name=nm)
        uv = np.array(self.uv, dtype=np.float32).reshape(-1)
        me.uv_layers["UVMap"].data.foreach_set("uv", uv)
        w = np.array(self.w, dtype=np.float32)
        w[:, 1] = 1.0 - w[:, 1]                                   # (the export writes v as 1 - v)
        me.uv_layers["UV2"].data.foreach_set("uv", w.reshape(-1))
        c0 = np.array(self.c0, dtype=np.float32)
        a = np.stack([c0[:, 0], 1.0 - c0[:, 1]], axis=1)
        b = np.stack([c0[:, 2], 1.0 - c0[:, 3]], axis=1)
        me.uv_layers["C0a"].data.foreach_set("uv", a.reshape(-1))
        me.uv_layers["C0b"].data.foreach_set("uv", b.reshape(-1))
        me.uv_layers.active = me.uv_layers["UVMap"]
        ca = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        col = np.ones((n, 4), dtype=np.float32)
        col[:, :3] = np.array(self.col, dtype=np.float32)
        ca.data.foreach_set("color", col.reshape(-1))
        me.color_attributes.active_color = ca
        me.color_attributes.render_color_index = 0
        if any(x is not None for x in self.nrm):
            # custom split normals: the given ones, the face's own elsewhere
            me.update()
            out = []
            for poly in me.polygons:
                for li in range(poly.loop_start, poly.loop_start + poly.loop_total):
                    nv = self.nrm[li]
                    out.append(tuple(nv.normalized()) if nv is not None else tuple(poly.normal))
            me.normals_split_custom_set(out)
        if mat is not None:
            me.materials.append(mat)
        ob = bpy.data.objects.new(name, me)
        (coll or bpy.context.scene.collection).objects.link(ob)
        return ob


# --- tubes (trunks, limbs, twigs, roots, stems) ------------------------------------------------------------------

def sweep(mb, pts, radii, sides, *, tile=(1.4, 1.4), v0=0.0, weight=None, phase=0.0, level=0, ao=None, moss=None,
          prof=None, cap=False, tint=(1, 1, 1)):
    """A ring swept along `pts` (parallel transport frames), quads between rings.
    weight(i) -> sway weight at point i; ao(p, d, i) -> occlusion 0..1; moss(p, d, i) -> 0..1;
    prof(i, a) -> radius multiplier round the ring (flutes, buttresses, gnarl). Returns the v coordinate at the end."""
    npt = len(pts)
    if npt < 2:
        return v0
    tans = []
    for k in range(npt):
        t = (pts[min(k + 1, npt - 1)] - pts[max(k - 1, 0)])
        tans.append(t.normalized() if t.length > 1e-9 else Vector((0, 0, 1)))
    nrm, _ = ortho_frame(tans[0])
    circ = max(1, round(2 * math.pi * radii[0] / tile[0]))
    rings = []
    along = v0
    for k in range(npt):
        if k > 0:
            ax = tans[k - 1].cross(tans[k])
            if ax.length > 1e-9:
                nrm.rotate(Matrix.Rotation(tans[k - 1].angle(tans[k]), 3, ax.normalized()))
            along += (pts[k] - pts[k - 1]).length / tile[1]
        bi = tans[k].cross(nrm).normalized()
        ring = []
        for j in range(sides + 1):
            a = 2 * math.pi * (j % sides) / sides
            d = (nrm * math.cos(a) + bi * math.sin(a)).normalized()
            r = radii[k] * (prof(k, a, d) if prof else 1.0)
            p = pts[k] + d * r
            idx = mb.vert(p) if j < sides else ring[0][0]
            ring.append((idx, d, j / sides * circ, along, p))
        rings.append(ring)
    wv = [weight(k) if weight else 0.0 for k in range(npt)]
    lv = level / 3.0
    for k in range(npt - 1):
        for j in range(sides):
            q = [rings[k][j], rings[k][j + 1], rings[k + 1][j + 1], rings[k + 1][j]]
            ks = [k, k, k + 1, k + 1]
            # Blender's front face is counter-clockwise from outside: ring k (j -> j+1) then ring k+1 (j+1 -> j)
            idx = [x[0] for x in q]
            uvs = [(x[2], x[3]) for x in q]
            # (the seam: the closing column's u is the circumference's whole tile count, not 0)
            if j == sides - 1:
                uvs[1] = (circ, q[1][3])
                uvs[2] = (circ, q[2][3])
            w = [(wv[kk], phase) for kk in ks]
            c0 = []
            for x, kk in zip(q, ks):
                o = ao(x[4], x[1], kk) if ao else 1.0
                m = moss(x[4], x[1], kk) if moss else 0.0
                c0.append((o, m, lv, 0.0))
            mb.face(idx, uvs, w, c0, [tint] * 4, [x[1] for x in q])
    if cap:
        last = rings[-1]
        c = mb.vert(pts[-1] + tans[-1] * radii[-1] * 0.15)
        for j in range(sides):
            idx = [last[j][0], last[j + 1][0], c]
            mb.face(idx, [(0.1, 0.1), (0.2, 0.1), (0.15, 0.2)], [(wv[-1], phase)] * 3, [(0.8, 0.0, lv, 0.0)] * 3,
                    [hcol(tint, 0.75)] * 3, [tans[-1]] * 3)
    return along


def path(rng, start, direction, length, seg, up=0.0, wig=0.0, droop=0.0, min_z=None):
    """A bending branch path: `up` bends toward +Z per metre (negative: gravity), `wig` random wander, `droop` extra sag
    growing with the distance (willow, birch twigs)."""
    n = max(2, min(28, int(length / seg) + 1))
    d = Vector(direction).normalized()
    p = Vector(start)
    out = [p.copy()]
    step = length / n
    for k in range(n):
        t = (k + 1) / n
        d = (d + Vector((0, 0, up * step - droop * t * step)) +
             Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * wig * step).normalized()
        if min_z is not None and p.z < min_z and d.z < 0.15:
            d = (d + Vector((0, 0, 0.5))).normalized()
        p = p + d * step
        out.append(p.copy())
    return out


def plen(pts):
    return sum((pts[i] - pts[i - 1]).length for i in range(1, len(pts)))


def at(pts, t):
    """Point and unit tangent at fraction t of the polyline (by index, as the branches are evenly stepped)."""
    f = clamp(t) * (len(pts) - 1)
    k = min(int(f), len(pts) - 2)
    p = pts[k].lerp(pts[k + 1], f - k)
    return p, (pts[k + 1] - pts[k]).normalized()


# --- cards ---------------------------------------------------------------------------------------------------------

ATLAS_N = 4                     # the leaf atlas: 4 x 4 cells (2048 px, 512 a cell)


def cell_rect(cell, cols=4, rows=4, pad=1.5 / 2048):
    """UV rect (u0, v0, u1, v1) of an atlas cell in Blender's convention (v up), cells counted from the image's top-left."""
    cx = cell % cols
    cy = cell // cols
    u0 = cx / cols + pad
    u1 = (cx + 1) / cols - pad
    v1 = 1.0 - cy / rows - pad
    v0 = 1.0 - (cy + 1) / rows + pad
    return (u0, v0, u1, v1)


def card(mb, base, up, side, size, rect, *, bend=0.12, segs=2, sway=(0.0, 0.0), flutter_phase=0.0, occl=1.0,
         normal_fn=None, tint=(1, 1, 1), flip=False, width=1.0, leaf=1.0, held=0.0, crop=None, hull=None):
    """One leaf card: its bottom centre (the pivot) at `base`, growing along `up` for `size` m, `width` x size wide along
    `side`, bent back by `bend` (fraction of the size) along its length in `segs` rows. sway = (branch weight, branch phase)
    of the twig that holds it; the card's own flutter weight runs 0 at the pivot to 1 at its tip (held: weight at the pivot).
    crop = (fu0, fu1, ft0, ft1) (26 Nov, the 144 fps order): the share of the cell (across, along) that holds leaf; the quad shrinks to
    it, UVs, pivot, wind weight and bend keep the values they had there (less empty texels, the same drawn picture).
    hull = [(f, t), ...] (the cell's own fractions, counter-clockwise: alpha_hull): ONE flat polygon cut to the opaque texels' hull in
    place of the quad (segs is 1: a flat card); positions, UVs and per-corner data are the quad's, read at the hull's corners."""
    up = Vector(up).normalized()
    side = Vector(side).normalized()
    nf = side.cross(up).normalized()
    u0, v0, u1, v1 = rect
    if hull is not None:
        ring = []
        tlo = min(t for _, t in hull)
        thi = max(t for _, t in hull)

        def at_t(tt):
            return Vector(base) + up * (size * tt) - nf * (bend * size * tt * tt)
        ca, cb = at_t(tlo), at_t(thi)                 # (the quad's own plane: its chord from the first row to the last)
        for g, t in hull:
            f = 1.0 - g if flip else g
            c = ca + (cb - ca) * ((t - tlo) / max(thi - tlo, 1e-6))
            p = c + side * (size * width * (f - 0.5))
            ring.append((mb.vert(p), (lerp(u0, u1, g), lerp(v0, v1, t)), t, p))
        if flip:
            ring.reverse()                      # (the mirror turns the polygon's winding: keep it facing as the quad did)
        mb.face([x[0] for x in ring], [x[1] for x in ring], [sway] * len(ring),
                [(lerp(held, 1.0, x[2]), flutter_phase, occl, leaf) for x in ring], [tint] * len(ring),
                [normal_fn(x[3]) if normal_fn else nf for x in ring])
        return
    if flip:
        u0, u1 = u1, u0
    rows = []
    fu0, fu1, ft0, ft1 = crop if crop else (0.0, 1.0, 0.0, 1.0)
    for s in range(segs + 1):
        t = lerp(ft0, ft1, s / segs)
        c = Vector(base) + up * (size * t) - nf * (bend * size * t * t)
        rr = []
        for f in (fu0, fu1):
            p = c + side * (size * width * (f - 0.5))
            rr.append((mb.vert(p), (lerp(u0, u1, f), lerp(v0, v1, t)), t, p))
        rows.append(rr)
    for s in range(segs):
        q = [rows[s][0], rows[s][1], rows[s + 1][1], rows[s + 1][0]]
        idx = [x[0] for x in q]
        uvs = [x[1] for x in q]
        w = [sway] * 4
        c0 = [(lerp(held, 1.0, x[2]), flutter_phase, occl, leaf) for x in q]
        nrm = [normal_fn(x[3]) if normal_fn else nf for x in q]
        mb.face(idx, uvs, w, c0, [tint] * 4, nrm)


# --- materials for the review renders ------------------------------------------------------------------------------

def _img(path, srgb=True):
    im = bpy.data.images.load(path, check_existing=True)
    im.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    return im


def bark_material(kind):
    """Principled bark with the baked set (albedo, normal, ORM) and the CUSTOM0 occlusion / moss from the mesh."""
    name = "bark_" + kind
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    alb = os.path.join(TEX, "bark_%s_albedo.png" % kind)
    if not os.path.exists(alb):
        b.inputs["Base Color"].default_value = (0.08, 0.065, 0.055, 1)
        return m
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.image = _img(alb)
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = _img(os.path.join(TEX, "bark_%s_normal.png" % kind), False)
    to = nt.nodes.new("ShaderNodeTexImage")
    to.image = _img(os.path.join(TEX, "bark_%s_orm.png" % kind), False)
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "UVMap"
    for t in (ta, tn, to):
        nt.links.new(uv.outputs[0], t.inputs[0])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(to.outputs[0], sep.inputs[0])
    c0 = nt.nodes.new("ShaderNodeUVMap")
    c0.uv_map = "C0a"                                 # (ao, 1 - moss)
    sc0 = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(c0.outputs[0], sc0.inputs[0])
    # albedo x texture AO x mesh AO, moss mixed in by the mesh's moss and the bark's cavities
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    nt.links.new(ta.outputs[0], mul.inputs["A"])
    comb = nt.nodes.new("ShaderNodeCombineColor")
    m1 = nt.nodes.new("ShaderNodeMath")
    m1.operation = "MULTIPLY"
    nt.links.new(sep.outputs[0], m1.inputs[0])
    nt.links.new(sc0.outputs[0], m1.inputs[1])
    for i in range(3):
        nt.links.new(m1.outputs[0], comb.inputs[i])
    nt.links.new(comb.outputs[0], mul.inputs["B"])
    moss = nt.nodes.new("ShaderNodeMix")
    moss.data_type = "RGBA"
    inv = nt.nodes.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    nt.links.new(sc0.outputs[1], inv.inputs[1])
    mm = nt.nodes.new("ShaderNodeMath")
    mm.operation = "MULTIPLY"
    nt.links.new(inv.outputs[0], mm.inputs[0])
    cav = nt.nodes.new("ShaderNodeMath")
    cav.operation = "MULTIPLY_ADD"
    cav.inputs[1].default_value = 0.6
    cav.inputs[2].default_value = 0.55
    nt.links.new(sep.outputs[2], cav.inputs[0])
    nt.links.new(cav.outputs[0], mm.inputs[1])
    nt.links.new(mm.outputs[0], moss.inputs["Factor"])
    nt.links.new(mul.outputs[2], moss.inputs["A"])
    moss.inputs["B"].default_value = (0.035, 0.11, 0.05, 1)
    nt.links.new(moss.outputs[2], b.inputs["Base Color"])
    nt.links.new(sep.outputs[1], b.inputs["Roughness"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.uv_map = "UVMap"
    nm.inputs["Strength"].default_value = 1.4
    nt.links.new(tn.outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], b.inputs["Normal"])
    if kind == "charred":
        em = nt.nodes.new("ShaderNodeMath")
        em.operation = "MULTIPLY"
        nt.links.new(ta.outputs[1], em.inputs[0])
        em.inputs[1].default_value = 6.0
        b.inputs["Emission Color"].default_value = (1.0, 0.32, 0.06, 1)
        nt.links.new(em.outputs[0], b.inputs["Emission Strength"])
    return m


def card_material(name, atlas, glow=(0.45, 1.0, 0.8), glow_k=3.0, trans_k=0.35):
    """Alpha-clipped two-sided cards on an atlas (albedo RGBA, normal, trans: r translucency, g occlusion, b glow)."""
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    m.use_backface_culling = False
    try:
        m.surface_render_method = "DITHERED"
    except Exception:
        pass
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
    alb = os.path.join(TEX, atlas + "_albedo.png")
    if not os.path.exists(alb):
        b.inputs["Base Color"].default_value = (0.05, 0.12, 0.06, 1)
        return m
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.image = _img(alb)
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = _img(os.path.join(TEX, atlas + "_normal.png"), False)
    tt = nt.nodes.new("ShaderNodeTexImage")
    tt.image = _img(os.path.join(TEX, atlas + "_trans.png"), False)
    col = nt.nodes.new("ShaderNodeVertexColor")
    col.layer_name = "Col"
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    nt.links.new(ta.outputs[0], mul.inputs["A"])
    nt.links.new(col.outputs[0], mul.inputs["B"])
    # crown occlusion (CUSTOM0.b) darkens the heart of a crown
    c0b = nt.nodes.new("ShaderNodeUVMap")
    c0b.uv_map = "C0b"
    sxb = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(c0b.outputs[0], sxb.inputs[0])
    occ = nt.nodes.new("ShaderNodeMath")
    occ.operation = "MULTIPLY_ADD"
    occ.inputs[1].default_value = 0.7
    occ.inputs[2].default_value = 0.3
    nt.links.new(sxb.outputs[0], occ.inputs[0])
    mo = nt.nodes.new("ShaderNodeMix")
    mo.data_type = "RGBA"
    mo.blend_type = "MULTIPLY"
    mo.inputs["Factor"].default_value = 1.0
    nt.links.new(mul.outputs[2], mo.inputs["A"])
    cc = nt.nodes.new("ShaderNodeCombineColor")
    for i in range(3):
        nt.links.new(occ.outputs[0], cc.inputs[i])
    nt.links.new(cc.outputs[0], mo.inputs["B"])
    nt.links.new(mo.outputs[2], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.6
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tt.outputs[0], sep.inputs[0])
    try:
        b.inputs["Subsurface Weight"].default_value = 0.0
        tr = nt.nodes.new("ShaderNodeMath")
        tr.operation = "MULTIPLY"
        tr.inputs[1].default_value = trans_k
        nt.links.new(sep.outputs[0], tr.inputs[0])
        nt.links.new(tr.outputs[0], b.inputs["Transmission Weight"])
    except KeyError:
        pass
    em = nt.nodes.new("ShaderNodeMath")
    em.operation = "MULTIPLY"
    em.inputs[1].default_value = glow_k
    nt.links.new(sep.outputs[2], em.inputs[0])
    nt.links.new(ta.outputs[0], b.inputs["Emission Color"])          # (the glow takes the texel's own hue, as the game's shader does)
    nt.links.new(em.outputs[0], b.inputs["Emission Strength"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = 1.0
    nt.links.new(tn.outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], b.inputs["Normal"])
    # alpha clip at 0.42 (the game's ALPHA_SCISSOR_THRESHOLD): a step on the atlas alpha
    gt = nt.nodes.new("ShaderNodeMath")
    gt.operation = "GREATER_THAN"
    gt.inputs[1].default_value = 0.42
    nt.links.new(ta.outputs[1], gt.inputs[0])
    nt.links.new(gt.outputs[0], b.inputs["Alpha"])
    return m


def flat_material(name, color, rough=0.8, emit=None, strength=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    col = m.node_tree.nodes.new("ShaderNodeVertexColor")
    col.layer_name = "Col"
    mix = m.node_tree.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    mix.inputs["A"].default_value = (*color, 1)
    m.node_tree.links.new(col.outputs[0], mix.inputs["B"])
    m.node_tree.links.new(mix.outputs[2], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = strength
    return m


# --- export --------------------------------------------------------------------------------------------------------

def tris(ob):
    me = ob.data
    me.calc_loop_triangles()
    return len(me.loop_triangles)


def export_glb(path, objs):
    """GLB with every UV layer (UV, UV2, CUSTOM0 halves), colour, custom normals and tangents; no images (the game's
    materials bring their textures), material names kept (the loader maps them)."""
    for o in bpy.context.selected_objects:
        o.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    # the exporter flattens a texture-driven emission strength (the charred bark's cracks) to its constant 6, so fruit_* and
    # snag_2 came out solid orange trunks (model review, 1 Dec): the file carries no emission (the game's bark_charred.tres
    # glows the cracks); restored after, so the review renders keep their embers
    lit = [m.node_tree.nodes["Principled BSDF"] for m in bpy.data.materials if m.node_tree and "Principled BSDF" in m.node_tree.nodes
           and m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].is_linked]
    keep = [tuple(b.inputs["Emission Color"].default_value) for b in lit]
    for b in lit:
        b.inputs["Emission Color"].default_value = (0, 0, 0, 1)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
                              export_texcoords=True, export_normals=True, export_tangents=False, export_materials="EXPORT",
                              export_image_format="NONE", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_attributes=False, export_extras=False, export_cameras=False, export_lights=False,
                              export_animations=False, export_skins=False, export_morph=False)
    for b, c in zip(lit, keep):
        b.inputs["Emission Color"].default_value = c
    print("FLORA exported", os.path.relpath(path, ROOT), os.path.getsize(path) // 1024, "KB",
          {o.name: tris(o) for o in objs if o.type == "MESH"})


def empty(name, loc, axis=None, scale=(1, 1, 1), coll=None):
    """A marker node (collision capsule, META): local Y along `axis` (Blender's Z-up axis vector), scaled."""
    e = bpy.data.objects.new(name, None)
    e.empty_display_type = "ARROWS"
    (coll or bpy.context.scene.collection).objects.link(e)
    if axis is not None:
        # Blender's Y axis maps to Godot's -Z, Z to Y: a Godot node whose local Y follows `axis` is a Blender object whose
        # local Z follows it, and the export turns the frame. So align local Z here; scale (r, r, half) -> Godot (r, half, r).
        q = Vector(axis).normalized().to_track_quat("Z", "Y")
        e.matrix_world = Matrix.Translation(loc) @ q.to_matrix().to_4x4() @ Matrix.Diagonal((scale[0], scale[2], scale[1], 1.0))
    else:
        e.location = loc
        e.scale = (scale[0], scale[2], scale[1])
    return e


# --- images --------------------------------------------------------------------------------------------------------

def save_png(path, arr, srgb=True):
    """arr: (h, w, 3|4) float 0..1, row 0 = the image's TOP."""
    h, w = arr.shape[:2]
    if arr.shape[2] == 3:
        arr = np.concatenate([arr, np.ones((h, w, 1), dtype=arr.dtype)], axis=2)
    im = bpy.data.images.new(os.path.basename(path), w, h, alpha=True, float_buffer=False)
    im.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    im.pixels.foreach_set(np.ascontiguousarray(np.flipud(np.clip(arr, 0, 1)).astype(np.float32)).reshape(-1))
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)


def load_png(path):
    """(h, w, 4) float, row 0 = the image's top (raw values, no colour transform)."""
    im = bpy.data.images.load(path)
    im.colorspace_settings.name = "Non-Color"
    w, h = im.size
    a = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return np.flipud(a.reshape(h, w, 4)).copy()


def dilate(rgb, alpha, steps=24):
    """Bleed colour out of the covered pixels into the transparent ones (no dark halo when mipmapped)."""
    rgb = rgb.copy()
    cov = alpha > 0.35                   # (a faint edge pixel divided by its tiny coverage is noise: re-grow it from the solid ones)
    for _ in range(steps):
        if cov.all():
            break
        acc = np.zeros_like(rgb)
        cnt = np.zeros(cov.shape, dtype=np.float32)
        # (shifted copies padded at the edge, never wrapped: a cell's bottom row must not bleed into its top)
        pc = np.pad(cov, 1)
        pr = np.pad(rgb, ((1, 1), (1, 1), (0, 0)))
        h, w = cov.shape
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1), (-1, 1), (1, -1)):
            sc = pc[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]
            sr = pr[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]
            acc += sr * sc[..., None]
            cnt += sc
        grow = (~cov) & (cnt > 0)
        rgb[grow] = acc[grow] / cnt[grow][:, None]
        cov = cov | grow
    if not cov.all():
        mean = rgb[cov].mean(axis=0) if cov.any() else np.zeros(3)
        rgb[~cov] = mean
    return rgb


# --- review renders (night, Cycles CPU) ----------------------------------------------------------------------------

def night_stage(ground=True, ground_color=(0.03, 0.035, 0.03)):
    """A night look-dev stage: deep blue-violet sky, a cold moon key, a warm low rim (a fire off to one side), dark ground."""
    sc = cycles(48, True)
    sc.cycles.transparent_max_bounces = 48       # (a crown is many alpha cards deep)
    view(sc, "AgX")
    sc.view_settings.look = "None"
    sc.view_settings.exposure = 0.0
    w = sc.world or bpy.data.worlds.new("World")
    sc.world = w
    w.use_nodes = True
    bg = next(nd for nd in w.node_tree.nodes if nd.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.010, 0.013, 0.030, 1)
    bg.inputs[1].default_value = 1.0
    for nm, rot, col, en, ang in (("RV_Moon", (0.95, 0.15, -0.7), (0.55, 0.66, 1.0), 2.2, 0.02),
                                  ("RV_Fire", (1.45, 0.0, 2.4), (1.0, 0.5, 0.18), 0.9, 0.2)):
        L = bpy.data.objects.get(nm)
        if not L:
            L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
            sc.collection.objects.link(L)
        L.rotation_euler = rot
        L.data.color = col
        L.data.energy = en
        L.data.angle = ang
    if ground and not bpy.data.objects.get("RV_Ground"):
        me = bpy.data.meshes.new("RV_Ground")
        s = 60.0
        me.from_pydata([(-s, -s, 0), (s, -s, 0), (s, s, 0), (-s, s, 0)], [], [(0, 1, 2, 3)])
        g = bpy.data.objects.new("RV_Ground", me)
        sc.collection.objects.link(g)
        gm = flat_material("RV_GroundMat", ground_color, 0.95)
        me.materials.append(gm)
    return sc


def _camera():
    sc = bpy.context.scene
    cam = bpy.data.objects.get("RV_Cam")
    if not cam:
        cam = bpy.data.objects.new("RV_Cam", bpy.data.cameras.new("RV_Cam"))
        sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def bounds(objs):
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi


def render_views(objs, out_png, views, res=(320, 480), lens=50, fill=1.15, target=None, samples=48):
    """Each view (azimuth deg, elevation deg) framed on the objects, stitched side by side into one PNG."""
    sc = bpy.context.scene
    sc.cycles.samples = samples
    cam = _camera()
    cam.data.lens = lens
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.film_transparent = False
    lo, hi = bounds(objs)
    ctr = target if target is not None else (lo + hi) * 0.5
    size = max(hi.z - lo.z, (hi.x - lo.x), (hi.y - lo.y) * 0.9)
    fov = 2 * math.atan(18.0 / lens) * min(1.0, res[0] / res[1] * 1.6)
    dist = size * fill / (2 * math.tan(fov / 2)) + max(hi.x - lo.x, hi.y - lo.y) * 0.4
    tiles = []
    for i, (az, el) in enumerate(views):
        a = math.radians(az)
        e = math.radians(el)
        d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
        cam.location = ctr + d * dist
        cam.rotation_euler = (ctr - cam.location).to_track_quat("-Z", "Y").to_euler()
        p = out_png.replace(".png", "_v%d.png" % i)
        sc.render.filepath = p
        bpy.ops.render.render(write_still=True)
        tiles.append(p)
    ims = [load_png(p) for p in tiles]
    strip = np.concatenate(ims, axis=1)
    save_png(out_png, strip[..., :3], srgb=False)
    for p in tiles:
        os.remove(p)
    print("FLORA review", out_png)
    return out_png


def closeup(out_png, loc, target, res=(1280, 720), lens=45, samples=64):
    sc = bpy.context.scene
    sc.cycles.samples = samples
    cam = _camera()
    cam.data.lens = lens
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.film_transparent = False
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print("FLORA review", out_png)
    return out_png


def save_blend(path):
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
    print("FLORA saved", os.path.relpath(path, ROOT))


# --- alpha hulls (26 Nov, the 144 fps order) ---------------------------------------------------------------------
# A card is a quad on an atlas cell and most of the cell's texels are empty (the shader discards them, after shading them as far as
# the discard: on a tile-based GPU every card behind another is shaded). `alpha_hull` cuts a card to a convex polygon round the
# cell's opaque texels instead: the same texels (and UVs) draw, the empty corners no longer rasterise.

_PNG_CACHE = {}


def _alpha_of(png):
    if png not in _PNG_CACHE:
        _PNG_CACHE[png] = load_png(png)[:, :, 3]
    return _PNG_CACHE[png]


def _cross(o, a, b):
    return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])


def convex_hull(pts):
    pts = sorted(set(pts))
    if len(pts) <= 2:
        return pts
    lo = []
    for p in pts:
        while len(lo) >= 2 and _cross(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    up = []
    for p in reversed(pts):
        while len(up) >= 2 and _cross(up[-2], up[-1], p) <= 0:
            up.pop()
        up.append(p)
    return lo[:-1] + up[:-1]                      # counter-clockwise (y up)


def _line_x(a, b, c, d):
    """Intersection of line a-b with line c-d (None when parallel)."""
    r = (b[0] - a[0], b[1] - a[1])
    s = (d[0] - c[0], d[1] - c[1])
    den = r[0] * s[1] - r[1] * s[0]
    if abs(den) < 1e-12:
        return None
    t = ((c[0] - a[0]) * s[1] - (c[1] - a[1]) * s[0]) / den
    return (a[0] + r[0] * t, a[1] + r[1] * t)


def simplify_cover(poly, nmax, lo=0.0, hi=1.0):
    """A counter-clockwise convex polygon cut to `nmax` vertices without losing any of its area: the edge whose removal adds the
    least area is dropped and its two neighbours extended to meet (the result stays inside [lo, hi]^2: a card never reads past
    its cell)."""
    poly = list(poly)
    while len(poly) > nmax:
        best = None
        n = len(poly)
        for i in range(n):
            a, b = poly[i], poly[(i + 1) % n]
            p0, p3 = poly[(i - 1) % n], poly[(i + 2) % n]
            x = _line_x(p0, a, b, p3)
            if x is None or not (lo - 1e-9 <= x[0] <= hi + 1e-9 and lo - 1e-9 <= x[1] <= hi + 1e-9):
                continue
            add = _cross(a, x, b) * 0.5             # (the triangle a, x, b lies outside the edge a-b, to its right: positive area)
            if add < -1e-9:
                continue
            if best is None or add < best[0]:
                best = (add, i, x)
        if best is None:                           # no clean extension: drop the vertex that carries the least area
            i = min(range(n), key=lambda k: abs(_cross(poly[(k - 1) % n], poly[k], poly[(k + 1) % n])))
            poly.pop(i)
        else:
            _, i, x = best
            j = (i + 1) % n
            poly[i] = x
            poly.pop(j)
    return poly


def alpha_hull(png, x0, y0, w, h, *, thr=0.08, pad=2, nmax=8):
    """The convex hull of a cell's opaque texels (alpha > thr, grown by `pad` texels), at most `nmax` vertices, as (f, t) pairs in
    the cell: f 0 -> 1 across (the image's left to right), t 0 -> 1 up (the image's bottom to top: a card's pivot is t = 0)."""
    a = _alpha_of(png)[y0:y0 + h, x0:x0 + w]
    ys, xs = np.nonzero(a > thr)
    if len(xs) == 0:
        return [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)]
    pts = []
    for y in np.unique(ys):
        row = xs[ys == y]
        for yy in (y - pad, y + 1 + pad):
            pts.append((float(max(row.min() - pad, 0)), float(min(max(yy, 0), h))))
            pts.append((float(min(row.max() + 1 + pad, w)), float(min(max(yy, 0), h))))
    hull = convex_hull([(x / w, 1.0 - y / h) for x, y in pts])
    return simplify_cover(hull, nmax)


def poly_area(p):
    return 0.5 * abs(sum(p[i][0] * p[(i + 1) % len(p)][1] - p[(i + 1) % len(p)][0] * p[i][1] for i in range(len(p))))


_LEAF_HULLS = {}


def leaf_hull(rect, nmax=6):
    """The alpha hull of the leaf-atlas cell (4 x 4 cells of 512 px, flora_cards.py) whose UV rect (cell_rect) is `rect`; None for any other rect."""
    key = (tuple(rect), nmax)
    if key not in _LEAF_HULLS:
        hull = None
        for cell in range(ATLAS_N * ATLAS_N):
            if cell_rect(cell) == tuple(rect):
                hull = alpha_hull(os.path.join(TEX, "flora_leaf_albedo.png"), (cell % 4) * 512, (cell // 4) * 512, 512, 512, nmax=nmax)
                break
        _LEAF_HULLS[key] = hull
    return _LEAF_HULLS[key]
