"""Shared hand of the wave-2 conversions (Luke, 24 Nov: every code-built model to Blender). Headless, one stage per process,
always under tools/blender/run_guarded.sh.

Frame as everywhere: Blender (x, y, z) = the game's local (x, -z, y); 1 BU = 1 m.

Materials (the glb carries names only; core/world/props_w2/w2_models.gd dresses them in Godot with the weather-aware
shaders, so the rain darkens and the frost rimes every one of them):
  w2s_<set>      a tiling PBR set, art/textures/r37_<set>_{albedo,normal,orm}.png (stone ashlar hewn timber iron wax cloth thatch
                 daub slate), metric box UVs (TILE metres a tile), vertex colour = baked AO x macro tone
  w2b_<name>     a unique bake, art/textures/props_w2/<name>_{albedo,normal,orm}.png (UV0 unwrapped)
  w2e_<kind>     light: window, glass, flame, rune, orb, coal (the lighting code drives `lit` per instance)
  w2c_<set>      a tiling set that moves in the weather's wind (sails, banners, rigging): vertex colour alpha = how free it is
Objects: <part>__<anything>; <name>_LOD1 / _LOD2 decimated copies; <name>-colonly collision.
"""
import bmesh
import bpy
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
import numpy as np
from mathutils import Vector, Matrix, noise

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
MODELS = os.path.join(ROOT, "art", "models", "props_w2")
BLEND = os.path.join(ROOT, "art", "blender", "props_w2")
TEX = os.path.join(ROOT, "art", "textures", "props_w2")
R37 = os.path.join(ROOT, "art", "textures")
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

TILE = {"stone": 6.0, "ashlar": 4.0, "hewn": 1.6, "timber": 2.0, "iron": 1.2, "wax": 0.5, "cloth": 1.5, "thatch": 3.0,
        "daub": 3.0, "slate": 2.4}
SETS = tuple(TILE.keys())
ALIAS = {"brass": ("iron", (2.2, 1.45, 0.55)), "bone": ("wax", (0.95, 0.88, 0.74)), "oak": ("timber", (0.78, 0.6, 0.45))}
TILE.update({"brass": 0.8, "bone": 0.4, "oak": 2.6})
EMIT = {"window": (1.0, 0.52, 0.2, 3.0), "glass": (1.0, 0.5, 0.18, 1.3), "flame": (1.0, 0.5, 0.15, 8.0),
        "rune": (0.45, 0.66, 1.0, 3.0), "orb": (0.55, 0.75, 1.0, 4.0), "coal": (1.0, 0.3, 0.06, 3.0)}


def arg(name, default=None):
    return args[args.index(name) + 1] if name in args else default


def fbm(p, octaves=4, lac=2.0, gain=0.5):
    a, f, s, n = 1.0, 1.0, 0.0, 0.0
    for _ in range(octaves):
        s += a * noise.noise(p * f)
        n += a
        a *= gain
        f *= lac
    return s / n


def smoothstep(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a + 1e-9)))
    return t * t * (3 - 2 * t)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.unit_settings.system = 'METRIC'
    for d in (MODELS, BLEND, TEX):
        os.makedirs(d, exist_ok=True)


# --- geometry, by material -----------------------------------------------------------------------------------
class Parts:
    """One bmesh per material key (w2s_timber, w2e_window ...). Every vert can carry a 'free' weight (cloth)."""

    def __init__(self):
        self.bm = {}

    def of(self, key):
        if key not in self.bm:
            self.bm[key] = bmesh.new()
        return self.bm[key]


def _M(c, rot=None, scale=(1, 1, 1)):
    r = rot if rot is not None else Matrix.Identity(3)
    return Matrix.Translation(Vector(c)) @ r.to_4x4() @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))


def rot(yaw=0.0, pitch=0.0, roll=0.0):
    """yaw about Z, pitch about X, roll about Y (applied roll, pitch, yaw)."""
    return (Matrix.Rotation(yaw, 3, 'Z') @ Matrix.Rotation(pitch, 3, 'X') @ Matrix.Rotation(roll, 3, 'Y'))


def box(P, key, c, size, r=None, bevel=0.0):
    bm = P.of(key)
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=_M(c, r, size))
    if bevel > 0.0:
        edges = list({e for v in res["verts"] for e in v.link_edges})
        bmesh.ops.bevel(bm, geom=edges, offset=bevel, segments=1, affect='EDGES', profile=0.5, clamp_overlap=True)
    return res["verts"]


def beam(P, key, a, b, w, h=None, up=Vector((0, 0, 1)), bevel=0.0):
    a, b = Vector(a), Vector(b)
    d = b - a
    L = d.length
    if L < 1e-5:
        return []
    x = d.normalized()
    u = Vector(up)
    if abs(x.dot(u)) > 0.98:
        u = Vector((1, 0, 0)) if abs(x.x) < 0.9 else Vector((0, 1, 0))
    y = u.cross(x).normalized()
    z = x.cross(y).normalized()
    R = Matrix((x, y, z)).transposed()
    return box(P, key, (a + b) * 0.5, (L, w, h or w), R, bevel)


def cyl(P, key, a, b, r0, r1=None, seg=10, cap=True):
    a, b = Vector(a), Vector(b)
    d = b - a
    L = d.length
    if L < 1e-5:
        return []
    q = d.to_track_quat('Z', 'Y')
    M = Matrix.Translation((a + b) * 0.5) @ q.to_matrix().to_4x4()
    res = bmesh.ops.create_cone(P.of(key), cap_ends=cap, cap_tris=False, segments=seg, radius1=r0,
                                radius2=(r0 if r1 is None else r1), depth=L, matrix=M)
    return res["verts"]


def tube(P, key, pts, radii, sides=8, cap=True, free=None):
    """A swept tube through pts (ring per point). free: per-point 0..1 wind weight (stored in the 'free' layer)."""
    bm = P.of(key)
    lay = bm.verts.layers.float.get("free") or bm.verts.layers.float.new("free")
    pts = [Vector(p) for p in pts]
    n = len(pts)
    rings = []
    prev_a = None
    for i, p in enumerate(pts):
        t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        t = t.normalized() if t.length > 1e-6 else Vector((0, 0, 1))
        ref = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
        a = (prev_a - t * prev_a.dot(t)).normalized() if prev_a is not None else t.cross(ref).normalized()
        if a.length < 1e-6:
            a = t.cross(ref).normalized()
        prev_a = a
        b2 = t.cross(a).normalized()
        ring = []
        for s in range(sides):
            ang = math.tau * s / sides
            v = bm.verts.new(p + (a * math.cos(ang) + b2 * math.sin(ang)) * radii[i])
            v[lay] = free[i] if free else 0.0
            ring.append(v)
        rings.append(ring)
    for i in range(n - 1):
        for s in range(sides):
            bm.faces.new((rings[i][s], rings[i][(s + 1) % sides], rings[i + 1][(s + 1) % sides], rings[i + 1][s]))
    if cap:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    return rings


def quad(P, key, a, b, c, d, two_sided=False, free=None):
    bm = P.of(key)
    lay = bm.verts.layers.float.get("free") or bm.verts.layers.float.new("free")
    vs = [bm.verts.new(Vector(p)) for p in (a, b, c, d)]
    for i, v in enumerate(vs):
        v[lay] = free[i] if free else 0.0
    bm.faces.new(vs)
    if two_sided:
        ws = [bm.verts.new(Vector(p)) for p in (d, c, b, a)]
        for i, v in enumerate(ws):
            v[lay] = (free[3 - i] if free else 0.0)
        bm.faces.new(ws)


def grid_sheet(P, key, corner, du, dv, nu, nv, warp=None, two_sided=True, free=None, keep=None):
    """A subdivided sheet (sails, banners): corner + du*u + dv*v, warp(u, v) -> offset Vector, free(u, v) -> 0..1,
    keep(u, v) -> False drops that cell (tears)."""
    bm = P.of(key)
    lay = bm.verts.layers.float.get("free") or bm.verts.layers.float.new("free")
    corner, du, dv = Vector(corner), Vector(du), Vector(dv)
    for side in ((0, 1) if two_sided else (0,)):
        vs = {}
        for i in range(nu + 1):
            for j in range(nv + 1):
                u, v = i / nu, j / nv
                p = corner + du * u + dv * v + (warp(u, v) if warp else Vector())
                vv = bm.verts.new(p)
                vv[lay] = free(u, v) if free else 0.0
                vs[(i, j)] = vv
        for i in range(nu):
            for j in range(nv):
                if keep and not keep((i + 0.5) / nu, (j + 0.5) / nv):
                    continue
                f = (vs[(i, j)], vs[(i + 1, j)], vs[(i + 1, j + 1)], vs[(i, j + 1)])
                bm.faces.new(f if side == 0 else f[::-1])


def ring_loft(P, key, rings, close_ends=True):
    bm = P.of(key)
    vr = [[bm.verts.new(Vector(p)) for p in ring] for ring in rings]
    n = len(vr[0])
    for i in range(len(vr) - 1):
        for j in range(n):
            bm.faces.new((vr[i][j], vr[i][(j + 1) % n], vr[i + 1][(j + 1) % n], vr[i + 1][j]))
    if close_ends:
        bm.faces.new(vr[0][::-1])
        bm.faces.new(vr[-1])
    return vr


def roughen(P, key, amp, freq=1.0, seed=0.0, up_only=False):
    """Nudge every vertex of a key by noise (hand-cut, weathered: no ruler-straight edges)."""
    bm = P.of(key)
    for v in bm.verts:
        o = Vector((seed, seed * 1.7, seed * 0.3))
        d = Vector((noise.noise(v.co * freq + o), noise.noise(v.co * freq + o + Vector((5.1, 0, 0))),
                    noise.noise(v.co * freq + o + Vector((0, 9.3, 0)))))
        if up_only:
            d = Vector((0, 0, d.z))
        v.co += d * amp


# --- tone: the macro layer multiplied on the tiling sets -------------------------------------------------------
def tone(key, co, n):
    """Macro tone for a set (moss on the tops of stone, damp at the foot, silvered and rotted timber, rust on iron)."""
    z = co.z
    damp = 1.0 - 0.35 * (1.0 - smoothstep(0.0, 1.6, z))
    nz = max(n.z, 0.0)
    if key in ("stone", "ashlar", "hewn"):
        moss = smoothstep(0.0, 0.4, fbm(co * 0.5 + Vector((7, 3, 1)), 3)) * (0.2 + 0.8 * nz) * 0.85
        v = 0.86 + 0.22 * fbm(co * 0.35 + Vector((1, 9, 4)), 3)
        r, g, b = v * damp, v * damp * 0.98, v * damp * 1.02
        # emerald moss (the dark-fantasy palette: jewel tones at dark values)
        r, g, b = r * (1 - moss) + 0.34 * moss, g * (1 - moss) + 0.62 * moss, b * (1 - moss) + 0.36 * moss
        return (r, g, b)
    if key in ("timber", "oak"):
        v = (0.9 + 0.2 * fbm(co * 0.8, 2)) * (0.7 + 0.3 * damp)
        rot_ = smoothstep(0.3, 0.75, fbm(co * 0.45 + Vector((2, 2, 2)), 2)) * 0.3
        return (v * (1 - rot_ * 0.3), v * (1 - rot_ * 0.15), v * (1 - rot_ * 0.45))
    if key == "slate":
        v = 0.85 + 0.25 * fbm(co * 0.6 + Vector((3, 1, 8)), 2)
        lich = smoothstep(0.25, 0.6, fbm(co * 0.9 + Vector((9, 9, 1)), 2)) * 0.5
        return (v * (1 - lich) + 0.55 * lich, v * (1 - lich) + 0.62 * lich, v * 1.05 * (1 - lich) + 0.4 * lich)
    if key == "iron":
        rust = smoothstep(-0.1, 0.4, fbm(co * 2.0, 2)) * 0.5
        return (0.85 + rust * 0.25, 0.85 - rust * 0.1, 0.88 - rust * 0.3)
    if key == "daub":
        v = 0.92 + 0.12 * fbm(co * 0.7, 2)
        soot = (1.0 - smoothstep(0.0, 1.2, z)) * 0.2
        return (v * damp * (1 - soot), v * damp * (1 - soot), v * damp * 0.96 * (1 - soot))
    return (0.92 * damp, 0.9 * damp, 0.88 * damp)


# --- finish: objects, UVs, colours ------------------------------------------------------------------------
def make_mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        m = bpy.data.materials.new(name)
        m.use_nodes = True
    return m


def finish(P, name, smooth_keys=(), toned=True):
    """Each bmesh -> object `<name>__<key>` with metric box UVs (tiling sets), vertex colour (tone x 1, AO later) and the
    material named after the key. Returns the objects."""
    objs = []
    for key, bm in P.bm.items():
        if not bm.faces:
            bm.free()
            continue
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.normal_update()
        kind, _, set_name = key.partition("_")
        tile = TILE.get(set_name, 2.0)
        uv = bm.loops.layers.uv.new("UVMap")
        col = bm.loops.layers.color.new("Col")
        free = bm.verts.layers.float.get("free")
        sm = key in smooth_keys
        for f in bm.faces:
            f.smooth = sm
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            grain = None
            if set_name in ("timber", "oak"):
                le = max(f.edges, key=lambda e: e.calc_length())
                d = (le.verts[1].co - le.verts[0].co).normalized()
                t1 = n.cross(d)
                if t1.length > 1e-6:
                    grain = (t1.normalized(), d)
            if set_name in ("slate", "thatch") and abs(n.z) > 0.2 and abs(n.z) < 0.98:
                down = Vector((0, 0, -1)) - n * (-n.z)
                down.normalize()
                side = n.cross(down).normalized()
                grain = (side, -down)
            for l in f.loops:
                co = l.vert.co
                if kind in ("w2s", "w2c"):
                    if grain is not None:
                        l[uv].uv = (co.dot(grain[0]) / tile, co.dot(grain[1]) / tile)
                    elif ax == 0:
                        l[uv].uv = (co.y / tile, co.z / tile)
                    elif ax == 1:
                        l[uv].uv = (co.x / tile, co.z / tile)
                    else:
                        l[uv].uv = (co.x / tile, co.y / tile)
                c = tone(set_name, co, l.vert.normal if sm else n) if (toned and kind in ("w2s", "w2c")) else (1, 1, 1)
                a = l.vert[free] if free is not None else 0.0
                l[col] = (c[0], c[1], c[2], a)
        me = bpy.data.meshes.new("%s__%s" % (name, key))
        bm.to_mesh(me)
        bm.free()
        me.materials.append(make_mat(key))
        ob = bpy.data.objects.new("%s__%s" % (name, key), me)
        bpy.context.scene.collection.objects.link(ob)
        me.color_attributes.active_color = me.color_attributes["Col"]
        me.color_attributes.render_color_index = list(me.color_attributes.keys()).index("Col")
        objs.append(ob)
    return objs


def link(objs, parent):
    for o in objs:
        o.parent = parent


def empty(name, loc=(0, 0, 0)):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.location = loc
    return e


# --- render setup and preview materials (what Godot will draw: the same textures, tiles and tone) -------------
def cycles(samples=32):
    sc = bpy.context.scene
    try:
        sc.render.engine = 'CYCLES'
    except TypeError:
        pass
    sc.cycles.device = 'CPU'
    sc.cycles.samples = samples
    try:
        sc.cycles.use_denoising = True
    except AttributeError:
        pass


def _img(path, non_color=False):
    im = bpy.data.images.load(path, check_existing=True)
    if non_color:
        im.colorspace_settings.name = 'Non-Color'
    return im


def preview_materials():
    """Give every w2* material its look (for the review renders; the glb exports names only)."""
    for m in bpy.data.materials:
        kind, _, rest = m.name.partition("_")
        if kind not in ("w2s", "w2c", "w2e", "w2b"):
            continue
        nt = m.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bs = nt.nodes.new("ShaderNodeBsdfPrincipled")
        nt.links.new(bs.outputs[0], out.inputs[0])
        if kind == "w2e":
            c = EMIT.get(rest, (1, 0.6, 0.3, 3.0))
            bs.inputs["Base Color"].default_value = (c[0] * 0.3, c[1] * 0.3, c[2] * 0.3, 1)
            bs.inputs["Emission Color"].default_value = (c[0], c[1], c[2], 1)
            bs.inputs["Emission Strength"].default_value = c[3]
            if rest == "glass":
                bs.inputs["Alpha"].default_value = 0.55
                bs.inputs["Base Color"].default_value = (0.35, 0.2, 0.08, 1)
            continue
        if kind == "w2b":
            base = os.path.join(TEX, rest + "_")
        else:
            src = ALIAS.get(rest, (rest, None))[0]
            base = os.path.join(TEX, "w2set_%s_" % src)        # the photoscanned set (w2_sets.py) over the hand-made r37 one
            if not os.path.exists(base + "albedo.png"):
                base = os.path.join(R37, "r37_%s_" % src)
        if not os.path.exists(base + "albedo.png"):
            continue
        uvn = nt.nodes.new("ShaderNodeUVMap")
        alb = nt.nodes.new("ShaderNodeTexImage")
        alb.image = _img(base + "albedo.png")
        nm = nt.nodes.new("ShaderNodeTexImage")
        nm.image = _img(base + "normal.png", True)
        orm = nt.nodes.new("ShaderNodeTexImage")
        orm.image = _img(base + "orm.png", True)
        for t in (alb, nm, orm):
            nt.links.new(uvn.outputs[0], t.inputs[0])
        if kind != "w2b":
            vc = nt.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            mul = nt.nodes.new("ShaderNodeMix")
            mul.data_type = 'RGBA'
            mul.blend_type = 'MULTIPLY'
            mul.inputs[0].default_value = 1.0
            nt.links.new(alb.outputs[0], mul.inputs[6])
            nt.links.new(vc.outputs[0], mul.inputs[7])
            nt.links.new(mul.outputs[2], bs.inputs["Base Color"])
            if rest in ALIAS:           # a bake-only set: another set's textures under a tint (brass on iron, bone on wax)
                tn = nt.nodes.new("ShaderNodeMix")
                tn.data_type = 'RGBA'
                tn.blend_type = 'MULTIPLY'
                tn.inputs[0].default_value = 1.0
                tn.inputs[7].default_value = ALIAS[rest][1] + (1.0,)
                nt.links.new(mul.outputs[2], tn.inputs[6])
                nt.links.new(tn.outputs[2], bs.inputs["Base Color"])
        else:
            nt.links.new(alb.outputs[0], bs.inputs["Base Color"])
        sep = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(orm.outputs[0], sep.inputs[0])
        nt.links.new(sep.outputs[1], bs.inputs["Roughness"])
        nt.links.new(sep.outputs[2], bs.inputs["Metallic"])
        nmap = nt.nodes.new("ShaderNodeNormalMap")
        nmap.inputs[0].default_value = 0.8
        nt.links.new(nm.outputs[0], nmap.inputs[1])
        nt.links.new(nmap.outputs[0], bs.inputs["Normal"])


def vertex_ao(objs, samples=24, dist=1.2, strength=0.75, floor=0.32):
    """Bake ambient occlusion into each object's vertex colour (multiplied on its tone). Every visible object occludes."""
    cycles(samples)
    sc = bpy.context.scene
    sc.render.bake.target = 'VERTEX_COLORS'
    w = bpy.data.worlds.new("aow") if sc.world is None else sc.world
    sc.world = w
    try:
        sc.world.light_settings.distance = dist
    except AttributeError:
        pass
    for o in objs:
        me = o.data
        if "Col" not in me.color_attributes:
            continue
        keep = [tuple(d.color) for d in me.color_attributes["Col"].data]
        ao = me.color_attributes.new("AO", 'FLOAT_COLOR', 'CORNER')
        me.color_attributes.active_color = ao
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        try:
            bpy.ops.object.bake(type='AO', target='VERTEX_COLORS')
        except RuntimeError as e:
            print("AO bake failed", o.name, e)
            me.color_attributes.remove(ao)
            me.color_attributes.active_color = me.color_attributes["Col"]
            continue
        aod = [d.color[0] for d in ao.data]
        col = me.color_attributes["Col"]
        for i, d in enumerate(col.data):
            a = floor + (1.0 - floor) * (1.0 - strength * (1.0 - aod[i]))
            k = keep[i]
            d.color = (k[0] * a, k[1] * a, k[2] * a, k[3])
        me.color_attributes.remove(me.color_attributes["AO"])
        me.color_attributes.active_color = col
        me.color_attributes.render_color_index = list(me.color_attributes.keys()).index("Col")


# --- bakes for unique-textured props ---------------------------------------------------------------------
def bake_set(low, high_objs, name, size=1024, samples=16, cage=0.03, normal=True):
    """Bake albedo (diffuse colour), roughness, metal, AO and tangent normals from `high_objs` (selected-to-active; or the low's
    own material when high_objs is empty) onto `low` (UV0). Writes TEX/<name>_{albedo,normal,orm}.png and gives the low
    the material w2b_<name>."""
    cycles(samples)
    sc = bpy.context.scene
    sc.render.bake.target = 'IMAGE_TEXTURES'
    sc.render.bake.margin = 8
    imgs = {}
    for k in ("albedo", "rough", "metal", "ao", "normal"):
        im = bpy.data.images.new("%s_%s" % (name, k), size, size, alpha=False, float_buffer=(k == "normal"))
        if k != "albedo":
            im.colorspace_settings.name = 'Non-Color'
        imgs[k] = im
    mat = bpy.data.materials.new("w2bake_" + name)
    mat.use_nodes = True
    low.data.materials.clear()
    low.data.materials.append(mat)
    tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
    mat.node_tree.nodes.active = tn
    sel = bool(high_objs)

    def go(kind, key, **kw):
        tn.image = imgs[key]
        bpy.ops.object.select_all(action='DESELECT')
        for h in high_objs:
            h.select_set(True)
        low.select_set(True)
        bpy.context.view_layer.objects.active = low
        bpy.ops.object.bake(type=kind, use_selected_to_active=sel, cage_extrusion=cage, margin=8, **kw)

    go('DIFFUSE', "albedo", pass_filter={'COLOR'})
    go('ROUGHNESS', "rough")
    # the metal pass: every source material's metallic routed to its emission for one EMIT bake, then put back
    saved = []
    for h in (high_objs or [low]):
        for m in h.data.materials:
            if m is None or not m.use_nodes:
                continue
            bs = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            if bs is None:
                continue
            ec, es = bs.inputs["Emission Color"], bs.inputs["Emission Strength"]
            saved.append((m, bs, tuple(ec.default_value), es.default_value, [l.from_socket for l in ec.links]))
            for l in list(ec.links):
                m.node_tree.links.remove(l)
            mt = bs.inputs["Metallic"]
            if mt.links:
                m.node_tree.links.new(mt.links[0].from_socket, ec)
            else:
                v = mt.default_value
                ec.default_value = (v, v, v, 1)
            es.default_value = 1.0
    go('EMIT', "metal")
    for m, bs, ecv, esv, src in saved:
        ec = bs.inputs["Emission Color"]
        for l in list(ec.links):
            m.node_tree.links.remove(l)
        ec.default_value = ecv
        bs.inputs["Emission Strength"].default_value = esv
        for s_ in src:
            m.node_tree.links.new(s_, ec)
    go('AO', "ao")
    if normal:
        go('NORMAL', "normal", normal_space='TANGENT')
    os.makedirs(TEX, exist_ok=True)
    px = lambda im: np.array(im.pixels[:], dtype=np.float32).reshape(size, size, 4)
    alb = imgs["albedo"]
    alb.filepath_raw = os.path.join(TEX, name + "_albedo.png")
    alb.file_format = 'PNG'
    alb.save()
    orm = np.ones((size, size, 4), dtype=np.float32)
    orm[..., 0] = px(imgs["ao"])[..., 0]
    orm[..., 1] = px(imgs["rough"])[..., 0]
    orm[..., 2] = px(imgs["metal"])[..., 0]
    oi = bpy.data.images.new(name + "_orm", size, size, alpha=False)
    oi.colorspace_settings.name = 'Non-Color'
    oi.pixels[:] = orm.ravel()
    oi.filepath_raw = os.path.join(TEX, name + "_orm.png")
    oi.file_format = 'PNG'
    oi.save()
    nim = imgs["normal"]
    if normal:
        n8 = bpy.data.images.new(name + "_normal8", size, size, alpha=False)
        n8.colorspace_settings.name = 'Non-Color'
        n8.pixels[:] = px(nim).ravel()
        n8.filepath_raw = os.path.join(TEX, name + "_normal.png")
        n8.file_format = 'PNG'
        n8.save()
    low.data.materials.clear()
    low.data.materials.append(make_mat("w2b_" + name))
    print("BAKED", name, size)


# --- LODs, collision, export ----------------------------------------------------------------------------------
def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def lods(objs, ratios=(0.45, 0.16), min_tris=300):
    """Decimated copies <obj>_LOD1, <obj>_LOD2 (skipped for small meshes). Returns the new objects."""
    out = []
    for o in objs:
        if tris(o) < min_tris:
            continue
        for i, r in enumerate(ratios):
            c = o.copy()
            c.data = o.data.copy()
            c.name = "%s_LOD%d" % (o.name, i + 1)
            c.data.name = c.name
            bpy.context.scene.collection.objects.link(c)
            md = c.modifiers.new("dec", 'DECIMATE')
            md.ratio = r
            md.use_collapse_triangulate = True
            bpy.ops.object.select_all(action='DESELECT')
            c.select_set(True)
            bpy.context.view_layer.objects.active = c
            bpy.ops.object.modifier_apply(modifier=md.name)
            out.append(c)
    return out


def colonly(P_or_objs, name):
    """Collision: a Parts of plain boxes/ramps (key 'col'), or a list of objects joined. Named <name>-colonly."""
    if isinstance(P_or_objs, Parts):
        bm = P_or_objs.of("col")
        me = bpy.data.meshes.new(name + "-colonly")
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0001)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name + "-colonly", me)
        bpy.context.scene.collection.objects.link(ob)
        return ob
    copies = []
    for o in P_or_objs:
        c = o.copy()
        c.data = o.data.copy()
        c.data.materials.clear()
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
    bpy.ops.object.select_all(action='DESELECT')
    for c in copies:
        c.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    if len(copies) > 1:
        bpy.ops.object.join()
    col = bpy.context.view_layer.objects.active
    col.name = name + "-colonly"
    col.data.name = col.name
    while col.data.color_attributes:
        col.data.color_attributes.remove(col.data.color_attributes[0])
    while col.data.uv_layers:
        col.data.uv_layers.remove(col.data.uv_layers[0])
    return col


def save_blend(name):
    os.makedirs(BLEND, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(BLEND, name + ".blend"), compress=True)


def export(objs, path, label, fix=True):
    if fix:
        import flicker_lib
        flicker_lib.fix_objects([o for o in objs if o.type == 'MESH' and "-colonly" not in o.name], label=label)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    total = sum(tris(o) for o in objs if o.type == 'MESH' and "-colonly" not in o.name and "_LOD" not in o.name)
    kw = dict(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
              export_materials='EXPORT', export_image_format='NONE', export_normals=True, export_texcoords=True)
    try:
        bpy.ops.export_scene.gltf(export_vertex_color='ACTIVE', **kw)
    except TypeError:
        bpy.ops.export_scene.gltf(**kw)
    print("EXPORTED %s -> %s: %d tris LOD0, objects %d" % (label, path, total, len(objs)))
    return total


# --- review renders in-process (the scene as built, with its real textures) -----------------------------------
def review(label, out, views, size=(1280, 720), samples=40, warm=(), moon=0.22, world=(0.012, 0.016, 0.034), exposure=0.0, ground=None):
    """views: [(loc, target, lens)]; warm: [(loc, energy[, colour])] point lights (a fire, a window's spill)."""
    preview_materials()
    os.makedirs(out, exist_ok=True)
    cycles(samples)
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.render.resolution_percentage = 100
    try:
        sc.view_settings.view_transform = 'AgX'
    except TypeError:
        pass
    sc.view_settings.exposure = exposure
    w = bpy.data.worlds.new("night")
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (world[0], world[1], world[2], 1)
    sc.world = w
    md = bpy.data.lights.new("moon", "SUN")
    md.energy = moon
    md.color = (0.62, 0.72, 1.0)
    md.angle = 0.02
    mo = bpy.data.objects.new("moon", md)
    sc.collection.objects.link(mo)
    mo.rotation_euler = (math.radians(55), 0.0, math.radians(-35))
    for w in warm:
        loc, e = w[0], w[1]
        d = bpy.data.lights.new("warm", "POINT")
        d.energy = e
        d.color = w[2] if len(w) > 2 else (1.0, 0.58, 0.28)    # (a third item: a cold light, the summit's orb and runes)
        d.shadow_soft_size = 0.15
        o = bpy.data.objects.new("warm", d)
        sc.collection.objects.link(o)
        o.location = loc
    for o in bpy.data.objects:
        if "-colonly" in o.name or "_LOD" in o.name:
            o.hide_render = True
    if ground is not None:          # a dark earth floor at z = ground (mossy, damp: the night's ground)
        bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, ground))
        gm = bpy.data.materials.new("ground")
        gm.use_nodes = True
        gb = next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        gb.inputs["Base Color"].default_value = (0.035, 0.04, 0.03, 1)
        gb.inputs["Roughness"].default_value = 0.9
        bpy.context.active_object.data.materials.append(gm)
    cd = bpy.data.cameras.new("cam")
    cd.clip_start = 0.05
    cd.clip_end = 1500
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for i, (loc, target, lens) in enumerate(views):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        cd.lens = lens
        sc.render.filepath = os.path.join(out, "%s_%02d.png" % (label, i))
        bpy.ops.render.render(write_still=True)
        print("REVIEW", sc.render.filepath)
