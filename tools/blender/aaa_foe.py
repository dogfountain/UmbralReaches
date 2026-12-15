"""The foes on the folk pipeline (9 Dec): a MakeHuman body shaped by the kind's own recipe (tools/blender/aaa_chars/<kind>.py:
MACRO and TARGETS, so each keeps its build), MakeHuman's photographed skin painted dead (tone, mottling, bruises, veins,
sunk eyes, the kind's wounds, lit where it glows), CC0 community clothes fitted by MPFB and torn in their pictures
(ragged hems and holes are alpha, not cut triangles), glowing irises, and the kind's own hard props carried over from
its old model. Every surface has an albedo, a normal and an occlusion-roughness-metal picture: the game's foe shader
(core/enemy/grunt_pbr_body.gdshaderinc) wears them as it wore the old bakes.

    blender -b --factory-startup -P tools/blender/aaa_foe.py -- --kind husk --props [--from OLD.glb]     once, from the old model
                                                (art/models/aaa/<kind>.glb while it is still the old one, or a kept copy of it)
    blender -b --factory-startup -P tools/blender/aaa_foe.py -- --kind husk [--blend FILE]

Writes art/models/aaa/<kind>.glb (the armature "UmbralHumanoid" on Godot's humanoid bone names, as aaa_folk.py makes it:
tools/aaa_import.gd retargets it like every shared-skeleton model). --props writes art/blender/foe_props/<kind>.blend.
"""
import importlib
import json
import math
import os
import re
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE]
import aaa_folk as F  # noqa: E402

LUM = np.array((0.2126, 0.7152, 0.0722), np.float32)
PROPS = os.path.join(F.ROOT, "art", "blender", "foe_props")
# One spec a kind, tools/blender/aaa_foes/<kind>.py (so two kinds are never one file's edit):
#   SPEC = {"skin": a MakeHuman skin (MPFB's data/skins), "flesh": the dead skin's colour, "bruise": where blood settled,
#           "glow": the eyes' (and wounds') light, "body": triangles kept of the skin its clothes cover whole (the skin that is
#           seen keeps every one: under_cloth, thin), "claws": their length in metres (or none),
#           "props": the old model's meshes carried over (hard gear, on their own bones), "hood": (lift, back) of a raised hood's rim,
#           "pieces": [(name, MPFB clothes asset, triangles kept, colour, flags, tear)]}
#     flags: aaa_folk's ("head": a raised hood, "skirt": hangs as one cloth), "hide": the skin under it is not drawn
#     tear: (bone, metres above its head) the cloth is torn off at, or None for the whole piece
#     "clear": (optional) names of long cloths (G_Robe) held clear of the legs under them in every pose the game plays (_clear.py), "under": (optional) the garments worn under those, kept clear of as well (the apron over the breeches)
#     "clear_deaths": (optional) True for a cloth closed all round (a habit): the drawn legs go in under it for the deaths too (_clear.draw_in)
#   def skin(c): optional, the kind's own marks on its skin (c: see paint_skin); returns an emission picture or None
#   def fit(name, o, P): optional, the kind's own fit of a piece as MPFB hung it, before it is weighted, cut and painted
#   def gear(arm, objs): optional, last touches to what it wears and carries (props are on); returns the objects or None
#   def cut(h, P): optional, the skin the kind never shows (under a whole robe, behind a raised hood) taken off the body
#     before it is thinned (bone groups still carry MakeHuman's names here)
#   def sparse(h): optional, how the copy of the body that the clearance pass reads is thinned (a kind with "clear"; without
#     it: all over to "body", the head, the hands and SPEC "keep"'s bone groups held, as the drawn body was until 14 Dec)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def noise3(p, freq, seed=0.0):
    """Value noise at points (n, 3), 0..1."""
    q = p.astype(np.float64) * freq + seed * 19.19
    i = np.floor(q)
    f = q - i
    f = f * f * (3.0 - 2.0 * f)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                h = np.sin((i[:, 0] + dx) * 127.1 + (i[:, 1] + dy) * 311.7 + (i[:, 2] + dz) * 74.7) * 43758.5453
                h -= np.floor(h)
                out = out + h * (f[:, 0] if dx else 1.0 - f[:, 0]) * (f[:, 1] if dy else 1.0 - f[:, 1]) * (f[:, 2] if dz else 1.0 - f[:, 2])
    return out.astype(np.float32)


def fbm(p, freq, seed=0.0, octaves=4):
    return sum(noise3(p, freq * 2 ** k, seed + k) / 2 ** k for k in range(octaves)) / (2.0 - 2.0 ** (1 - octaves))


def posmap(o, size, normals=False):
    """Each texel's place on the mesh at rest (metres) and whether a face covers it: the painters work in the body's
    own space (a seam down the gut, a hem at the knee), at the picture's resolution, not the mesh's. normals: also each
    texel's face normal (the surfaces pass lays its materials on by it), returned third."""
    me = o.data
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    tri = np.empty(n * 3, np.int32)
    me.loop_triangles.foreach_get("vertices", tri)
    lp = np.empty(n * 3, np.int32)
    me.loop_triangles.foreach_get("loops", lp)
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    P = co.reshape(-1, 3)[tri].reshape(n, 3, 3)
    U = uv.reshape(-1, 2)[lp].reshape(n, 3, 2) * size - 0.5
    pos = np.zeros((size, size, 3), np.float32)
    hit = np.zeros((size, size), bool)
    fn = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
    fn /= np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    nrm = np.zeros((size, size, 3), np.float32)
    for a in range(n):
        u = U[a]
        x0, y0 = np.maximum(np.floor(u.min(0)).astype(int) - 1, 0)
        x1, y1 = np.minimum(np.ceil(u.max(0)).astype(int) + 1, size - 1)
        d = (u[1, 1] - u[2, 1]) * (u[0, 0] - u[2, 0]) + (u[2, 0] - u[1, 0]) * (u[0, 1] - u[2, 1])
        if x1 < x0 or y1 < y0 or abs(d) < 1e-9:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1), np.arange(y0, y1 + 1))
        w0 = ((u[1, 1] - u[2, 1]) * (gx - u[2, 0]) + (u[2, 0] - u[1, 0]) * (gy - u[2, 1])) / d
        w1 = ((u[2, 1] - u[0, 1]) * (gx - u[2, 0]) + (u[0, 0] - u[2, 0]) * (gy - u[2, 1])) / d
        w2 = 1.0 - w0 - w1
        m = (w0 >= -0.03) & (w1 >= -0.03) & (w2 >= -0.03)          # (a hair over the edge: no seam of unpainted texels)
        if m.any():
            pos[y0:y1 + 1, x0:x1 + 1][m] = w0[m, None] * P[a, 0] + w1[m, None] * P[a, 1] + w2[m, None] * P[a, 2]
            nrm[y0:y1 + 1, x0:x1 + 1][m] = fn[a]
            hit[y0:y1 + 1, x0:x1 + 1] |= m
    for _ in range(6):                                              # and bled past every island's edge (mip levels read there)
        for ax, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
            take = np.roll(hit, s, ax) & ~hit
            pos[take] = np.roll(pos, s, ax)[take]
            nrm[take] = np.roll(nrm, s, ax)[take]
            hit |= take
    return (pos, hit, nrm) if normals else (pos, hit)


def uv_fit(o):
    """The faces that are left fill the whole picture (a robe torn off at the chest kept a tenth of its own): returns the
    box of the old picture they lay in."""
    uv = np.empty(len(o.data.loops) * 2, np.float32)
    layer = o.data.uv_layers.active.data
    layer.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2)
    lo, hi = uv.min(0), uv.max(0)
    layer.foreach_set("uv", ((uv - lo) / (hi - lo)).ravel())
    return lo, hi


def boxed(img, size, box):
    """The part of a picture inside a UV box, at size x size."""
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    lo, hi = box
    t = (np.arange(size) + 0.5) / size
    ys = np.clip(((lo[1] + t * (hi[1] - lo[1])) * h).astype(int), 0, h - 1)
    xs = np.clip(((lo[0] + t * (hi[0] - lo[0])) * w).astype(int), 0, w - 1)
    return a.reshape(h, w, 4)[ys][:, xs]


def pixels(img, size):
    if img.size[0] != size or img.size[1] != size:
        img = img.copy()
        img.scale(size, size)
    a = np.empty(size * size * 4, np.float32)
    img.pixels.foreach_get(a)
    return a.reshape(size, size, 4)


def image(name, a, tmp, data=False):
    h, w = a.shape[:2]
    if a.shape[2] == 3:
        a = np.dstack([a, np.ones((h, w), np.float32)])
    img = bpy.data.images.new(name, w, h, alpha=True)
    if data:
        img.colorspace_settings.name = "Non-Color"
    img.pixels.foreach_set(np.ascontiguousarray(np.clip(a, 0.0, 1.0), np.float32).ravel())
    img.filepath_raw = os.path.join(tmp, name + ".png")
    img.file_format = "PNG"
    img.save()
    img.pack()
    return img


def bleed(a, valid, rounds=110):
    """`a` (h, w, c) with the texels outside `valid` filled from the ones inside (each round: the mean of its valid neighbours):
    a picture's margin is one flat tone, and a decimated face whose UVs cut across a concave island edge shows it as a hard patch (F-05)."""
    a, valid = a.copy(), valid.copy()
    for _ in range(rounds):
        s, n = np.zeros_like(a), np.zeros(valid.shape, np.float32)
        for ax in (0, 1):
            for d in (1, -1):
                v = np.roll(valid, d, ax)
                s += np.roll(a, d, ax) * v[..., None]
                n += v
        take = ~valid & (n > 0)
        if not take.any():
            break
        a[take] = s[take] / n[take][:, None]
        valid |= take
    return a


def flat(rgb):
    return np.tile(np.array(rgb, np.float32), (8, 8, 1))


def blur(a):
    return (a + np.roll(a, 1, 0) + np.roll(a, -1, 0) + np.roll(a, 1, 1) + np.roll(a, -1, 1)) / 5.0


def lowpass(a, m, r):
    """`a` (h, w or h, w, c) blurred over a box of r texels each way (three passes), counting only the texels of the mask `m`:
    the empty picture round an island does not bleed into it."""
    def box(x):
        for ax in (0, 1):
            pad = [(0, 0)] * x.ndim
            pad[ax] = (r + 1, r)
            c = np.cumsum(np.pad(x, pad), axis=ax)
            n = x.shape[ax]
            x = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=ax) - np.take(c, np.arange(n), axis=ax)
        return x
    w = m.astype(np.float32)
    num = a * (w if a.ndim == 2 else w[..., None])
    for _ in range(3):
        num, w = box(num), box(w)
    return num / np.maximum(w if a.ndim == 2 else w[..., None], 1e-4)


def normal(height, k):
    """A tangent-space normal picture (green up, as glTF wants) from a height picture."""
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * k
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * k
    n = np.dstack([-gx, -gy, np.ones_like(height)])
    return n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5


def material(o, name, tmp, alb, nrm, orm, emit=None, cut=False, double=False):
    """One Principled material from pictures: what the glTF carries and the game's foe shader reads."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    def tex(a, tag, data):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = image("%s_%s" % (name, tag), a, tmp, data)
        return t
    ta = tex(alb, "albedo", False)
    nt.links.new(ta.outputs["Color"], b.inputs["Base Color"])
    if cut:                                                # (rounded: the exporter writes MASK at 0.5, not BLEND, sorted and soft)
        rd = nt.nodes.new("ShaderNodeMath")
        rd.operation = "ROUND"
        nt.links.new(ta.outputs["Alpha"], rd.inputs[0])
        nt.links.new(rd.outputs[0], b.inputs["Alpha"])
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tex(nrm, "normal", True).outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tex(orm, "orm", True).outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    g = bpy.data.node_groups.get("glTF Material Output")
    if g is None:
        g = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        g.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gn = nt.nodes.new("ShaderNodeGroup")
    gn.node_tree = g
    nt.links.new(sep.outputs["Red"], gn.inputs["Occlusion"])
    if emit is not None:
        nt.links.new(tex(emit, "emit", False).outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = 1.0
    m.use_backface_culling = not double
    o.data.materials.clear()
    o.data.materials.append(m)


def pictures(o):
    """(the asset's colour picture, its normal picture or None)."""
    imgs = [n.image for n in o.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and n.image]
    nrm = next((i for i in imgs if "norm" in i.name.lower() or i.colorspace_settings.name == "Non-Color"), None)
    return next(i for i in imgs if i is not nrm), nrm


def paint_skin(h, arm, spec, P, tmp, marks=None, size=2048, valid=None):
    """The photographed skin, dead: its light and dark kept (pores, lips, nails, knuckles), its colour gone to the kind's
    flesh; settled blood in blotches, veins under it, the eyes sunk in dark pits, dirt up the feet and hands."""
    photo = pixels(pictures(h)[0], size)[..., :3]
    if valid is not None:                                          # (the texels the undecimated body really covers: its margin is not skin)
        photo = bleed(photo, valid)
    pos, hit = posmap(h, size)
    p = pos[hit]
    lum = photo @ LUM
    ref = float(np.percentile(lum[hit], 85))
    flesh, bruise = np.array(spec["flesh"], np.float32), np.array(spec["bruise"], np.float32)
    alb = flesh * (np.clip(lum / ref, 0.0, 1.3) ** 1.2)[..., None]
    shade = np.clip(lum[hit] / ref, 0.0, 1.3) ** 1.2
    col = alb[hit] * 0.82 + photo[hit] * (float(flesh.mean()) / max(float(photo[hit].mean()), 1e-3)) * 0.18
    mot = fbm(p, 7.0, 1.0)
    col *= (0.62 + 0.62 * smooth(0.25, 0.75, mot))[:, None]
    br = smooth(0.5, 0.68, fbm(p, 4.5, 5.0))
    col = col * (1.0 - 0.6 * br[:, None]) + bruise * (shade * 0.6 * br)[:, None]
    low = 0.3 + 0.7 * (1.0 - smooth(P["neck_01"].z, P["neck_01"].z + 0.07, p[:, 2]))      # (the face keeps its own lines)
    vein = (1.0 - smooth(0.0, 0.022, np.abs(fbm(p, 7.0, 9.0, 3) - 0.5))) * smooth(0.4, 0.58, fbm(p, 3.0, 13.0)) * low
    col = col * (1.0 - 0.55 * vein[:, None]) + np.array((0.07, 0.08, 0.16), np.float32) * (0.55 * vein)[:, None]
    crack = (1.0 - smooth(0.0, 0.05, np.abs(noise3(p, 85.0, 4.0) - 0.5))) * low            # the skin dried and crazed
    col *= (1.0 - 0.22 * crack)[:, None]
    b = arm.data.bones
    pit = np.ones(len(p), np.float32)
    for s in "lr":
        pit *= 0.42 + 0.58 * smooth(0.013, 0.036, np.linalg.norm(p - np.array(b["lid_" + s].head_local), axis=1))
        pit *= 0.62 + 0.38 * smooth(0.05, 0.15, np.linalg.norm(p - np.array(b["middle_02_" + s].head_local), axis=1))
    pit *= 0.5 + 0.5 * smooth(0.0, 0.3, p[:, 2] + 0.12 * (fbm(p, 9.0, 21.0) - 0.5))      # the road's dirt up the shins
    pit *= 0.72 + 0.28 * smooth(0.35, 0.6, fbm(p, 2.5, 31.0))                             # and old soil on the rest
    col *= pit[:, None]
    rough = 0.62 + 0.25 * (mot - 0.5) - 0.2 * br
    ao = 0.55 + 0.45 * pit
    high = blur(lum)
    hh = high[hit] + 0.06 * vein - 0.07 * crack
    # the soles are black in the photographed atlas (a flat black disc from below; the 10 Dec critique): the underside of each foot
    # (by where it is, not by how dark: the atlas is dark but not black there) calloused, road-dirty leather, a lighter
    # earth brown than the flesh, matt, with a relief of its own
    sole = smooth(p[:, 2].min() + 0.03, p[:, 2].min() + 0.011, p[:, 2])
    leather = (flesh * 0.55 + np.array((0.075, 0.058, 0.04), np.float32)) * (0.55 + 0.8 * fbm(p, 110.0, 61.0))[:, None] * (0.7 + 0.55 * fbm(p, 14.0, 63.0))[:, None]
    col = col * (1.0 - sole[:, None]) + leather * sole[:, None]
    rough = rough * (1.0 - sole) + 0.9 * sole
    hh = hh + 0.3 * sole * (fbm(p, 120.0, 65.0) - 0.5) + 0.12 * sole * (fbm(p, 20.0, 67.0) - 0.5)
    # the kind's own marks, painted in the body's space at the picture's resolution. c: p (n, 3: each texel's place, metres,
    # x the body's left, -y its front, z up), P (bone -> head, MakeHuman's names), col (n, 3), height, ao, rough, glow (n: 0..1,
    # lit in the kind's glow colour), all arrays to change in place, and smooth, noise3, fbm
    c = {"p": p, "P": P, "col": col, "height": hh, "ao": ao, "rough": rough, "glow": np.zeros(len(p), np.float32),
         "smooth": smooth, "noise3": noise3, "fbm": fbm}
    emit = None
    if marks:
        marks(c)
    if c["glow"].any():
        emit = np.zeros((size, size, 3), np.float32)
        emit[hit] = np.array(spec["glow"], np.float32) * c["glow"][:, None]
    alb[hit] = col
    high[hit] = hh
    orm = np.zeros((size, size, 3), np.float32)
    orm[..., 0], orm[..., 1] = 1.0, 0.62
    orm[hit] = np.stack([ao, rough, np.zeros_like(ao)], 1)
    material(h, "Skin", tmp, alb, normal(high, 9.0), orm, emit)


def paint_cloth(o, name, colour, zc, tmp, seed, size=1024):
    """The asset's weave and folds in the kind's colour, stained, darker and wetter to the hem; torn off at `zc` (a height,
    None = whole) in long ragged tongues with holes above them: alpha, so the tear is as fine as the picture."""
    src, nimg = pictures(o)
    box = uv_fit(o)
    px = boxed(src, size, box)
    lum = px[..., :3] @ LUM
    pos, hit = posmap(o, size)
    p = pos[hit]
    solid = hit & (px[..., 3] > 0.5)
    ref = float(np.percentile(lum[solid], 90)) if solid.any() else 1.0
    # the asset's picture carries its baked light (a cloth's folds and a hood's polygons as large pale and dark shapes, drawn on
    # a figure that moves and is lit again): only its weave is kept, the large light flattened out (10 Dec: faceted dark
    # triangles on a hood, pale streaks down a robe)
    inside = solid if solid.sum() > 0.3 * hit.sum() else hit
    flatten = lowpass(lum, inside, max(size // 40, 4)) + 0.04 * ref
    weave = np.clip(0.85 + 1.3 * (lum / flatten - 1.0), 0.0, 1.0)
    alb = np.dstack([np.array(colour, np.float32) * (0.4 + 0.6 * weave)[..., None], hit.astype(np.float32)])   # (whole inside its islands: a slit in the asset's alpha showed what was behind)
    stain = fbm(p, 6.0, seed)
    col = alb[hit][:, :3] * (0.55 + 0.7 * stain)[:, None]
    soil = smooth(0.52, 0.7, fbm(p, 3.0, seed + 9.0))[:, None] * 0.6      # old blood and grave soil, soaked in
    col = col * (1.0 - soil) + np.array((0.07, 0.05, 0.04), np.float32) * soil
    a = alb[hit][:, 3]
    rough = np.full(len(p), 0.93, np.float32)
    if zc is not None:
        xy = p * np.array((1.0, 1.0, 0.0), np.float32)
        line = zc + 0.2 * (fbm(xy, 9.0, seed + 2.0) - 0.5) + 0.12 * np.abs(fbm(xy, 70.0, seed + 3.0) - 0.5) \
            + 0.2 * smooth(0.62, 0.78, fbm(xy, 26.0, seed + 4.0))
        up = p[:, 2] - line
        hole = (fbm(p, 15.0, seed + 5.0) > 0.68 + 0.5 * smooth(0.0, 0.07, up))             # (frayed at the hem: no pinholes up the cloth)
        a = a * (up > 0.0) * ~hole
        wet = 1.0 - smooth(0.0, 0.16, up)
        col *= (1.0 - 0.5 * wet)[:, None]
        rough -= 0.25 * wet
    alb[hit] = np.column_stack([col, a])
    if nimg:                                               # (its normals' large tilt flattened as well: only the weave's relief)
        nrm = boxed(nimg, size, box)[..., :3]
        t = nrm[..., :2] * 2.0 - 1.0
        t = t - lowpass(t, inside, max(size // 40, 4))
        nrm = np.dstack([t * 0.5 + 0.5, np.sqrt(np.clip(1.0 - (t ** 2).sum(-1), 0.0, 1.0)) * 0.5 + 0.5])
    else:
        nrm = normal(blur(lum), 3.0)
    orm = np.zeros((size, size, 3), np.float32)
    orm[..., 0], orm[..., 1] = 1.0, 0.93
    orm[hit] = np.stack([0.55 + 0.45 * weave[hit], rough, np.zeros(len(p), np.float32)], 1)
    material(o, name, tmp, alb, nrm, orm, None, True, True)


def crop(o, z):
    """The faces wholly under a height are gone (the cloth the tear takes: nothing draws there)."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(v.co.z < z for v in f.verts)], context="FACES")
    bm.to_mesh(o.data)
    bm.free()


def hide_under(h, z0, z1, groups):
    """The skin between two heights that a whole cloth covers is not there to poke through it at a stride."""
    import bmesh
    ids = {h.vertex_groups[g].index for g in groups if g in h.vertex_groups}
    top = {v.index: max(v.groups, key=lambda g: g.weight).group for v in h.data.vertices if v.groups}
    bm = bmesh.new()
    bm.from_mesh(h.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(z0 < v.co.z < z1 and top.get(v.index) in ids for v in f.verts)],
                     context="FACES")
    bm.to_mesh(h.data)
    bm.free()


def solid(o, n=4, part=False):
    """Which of a worn piece's triangles (its loop triangles, in their order: an array of bool) are cloth all over: its tear
    is alpha (paint_cloth), so a triangle with a transparent texel at any of 15 places on it is a hem's rag or a hole, and
    covers nothing. `part`: those with cloth at any of the 15 instead (the rags too: all of the piece that is drawn)."""
    me = o.data
    me.calc_loop_triangles()
    m = len(me.loop_triangles)
    lp, uv = np.empty(m * 3, np.int32), np.empty(len(me.loops) * 2, np.float32)
    me.loop_triangles.foreach_get("loops", lp)
    me.uv_layers.active.data.foreach_get("uv", uv)
    img = pictures(o)[0]
    a = pixels(img, img.size[0])[..., 3]
    w = np.array([(i, j, n - i - j) for i in range(n + 1) for j in range(n + 1 - i)], np.float32) / n
    at = np.clip((np.einsum("kc,mcd->mkd", w, uv.reshape(-1, 2)[lp].reshape(m, 3, 2)) * a.shape[0]).astype(int), 0, a.shape[0] - 1)
    return (np.any if part else np.all)(a[at[..., 1], at[..., 0]] > 0.5, 1)


def under_cloth(h, cloths, rings=2, rays=96):
    """Which of the body's vertices a worn piece covers whole (a list of bool): from each one, every way out over its own
    side of the skin (`rays` ways round the sphere: those more than 15 degrees off the skin, and no steeper down than 30
    degrees, where no eye is: up a skirt from under its hem) ends on solid cloth. A way that slips out under a hem, through
    a tear, a neckline, a cuff or a hood's opening makes it seen; so does cloth that lies in the skin. The body itself
    hides nothing (an armpit opens at a stride). `rings`: the covered skin's outer rings of vertices count as seen too (a
    cloth slides a few centimetres over the skin when the foe moves).
    First the skin that stands through a piece at rest goes back under it: a vertex with solid cloth, facing its way, up
    to 2 cm behind it is put 3 mm under that cloth (the Husk's navel through its kilt's band: with all its triangles kept
    it stood out as a knob, where the thinned skin had only dented the cloth)."""
    me = h.data
    P = [me_.vertices[i].co for me_, ok in ((o.data, solid(o)) for o in cloths) for t, k in zip(me_.loop_triangles, ok) if k for i in t.vertices]
    if not P:
        return [False] * len(me.vertices)
    tree = BVHTree.FromPolygons(P, [(i, i + 1, i + 2) for i in range(0, len(P), 3)])
    back = [(v, at, v.normal.copy()) for v in me.vertices for at, nrm, _i, _d in (tree.ray_cast(v.co - v.normal * 0.0005, -v.normal, 0.02),)
            if at is not None and nrm.dot(v.normal) > 0.3]
    for v, at, n in back:
        v.co = at - n * 0.003
    me.update()
    # and the skin between its vertices: a triangle whose corners lie under the cloth still came through it where the
    # cloth creases (the Husk's belly in slivers through the fold of its kilt, 15 Dec), or lay in it where they touch.
    # Seven places on every triangle; one that stands up to 5 mm through solid cloth facing its way, or lies less than
    # 1.5 mm under it, takes the triangle's corners in until it is 3 mm under: 8 mm at most for any vertex (cloth further
    # behind is the pass above's, once: a foot went up through the layers of its boot, each push finding the next).
    moved = {}
    for _ in range(3):
        push = {}
        for t in me.polygons:
            vs = [me.vertices[i] for i in t.vertices]
            mid = sum((v.co for v in vs), Vector()) / len(vs)
            worst = 0.0
            for q in [mid] + [q for k, v in enumerate(vs) for q in ((v.co + mid) / 2, (v.co + vs[(k + 1) % len(vs)].co) / 2)]:
                at, nrm, _i, far = tree.ray_cast(q + t.normal * 0.006, -t.normal, 0.011)
                if at is not None and nrm.dot(t.normal) > 0.3 and far > 0.0045:
                    worst = max(worst, far - 0.003)
            if worst:
                for v in vs:
                    push[v.index] = max(push.get(v.index, 0.0), worst)
        push = {i: min(d, 0.008 - moved.get(i, 0.0)) for i, d in push.items() if moved.get(i, 0.0) < 0.008}
        if not push:
            break
        for i, d in push.items():
            me.vertices[i].co -= me.vertices[i].normal * d
            moved[i] = moved.get(i, 0.0) + d
        me.update()
    print("FOE skin through cloth: %d vertices put back under it, %d more for the skin between them (%.1f mm at most)" % (len(back), len(moved), max(moved.values(), default=0.0) * 1000.0))
    k = np.arange(rays) + 0.5
    z, lon = 1.0 - 2.0 * k / rays, k * math.pi * (3.0 - math.sqrt(5.0))
    ways = [Vector(d) for d in np.stack([np.sqrt(1.0 - z * z) * np.cos(lon), np.sqrt(1.0 - z * z) * np.sin(lon), z], 1) if d[2] > -0.5]
    on = [all(tree.ray_cast(v.co + v.normal * 0.001, d, 3.0)[0] is not None for d in ways if d.dot(v.normal) > 0.25) for v in me.vertices]
    for _ in range(rings):
        for i in {i for e in me.edges if on[e.vertices[0]] != on[e.vertices[1]] for i in e.vertices}:
            on[i] = False
    return on


def thin(h, on, keep):
    """Fewer triangles only among the vertices `on` picks (under_cloth), to the share `keep` of the triangles wholly theirs:
    the collapse is weighted so that it is paid there alone (Blender adds 8 x an edge's length to the cost of a held
    edge, thousands of times a covered one's own), and every vertex that is seen keeps its place. A blanket ratio
    (aaa_folk.decimate at 0.35-0.45, the fingers and toes not held) left a torso of a hundred uneven triangles, a wedge
    for a thumb and blocks for toes (14 Dec): MakeHuman's own 26,756 triangles are the detail, wherever they show."""
    me = h.data
    me.calc_loop_triangles()
    total = len(me.loop_triangles)
    n = sum(1 for t in me.loop_triangles if all(on[i] for i in t.vertices))
    seen = len(on) - sum(on)
    if n and keep < 0.999:
        g = h.vertex_groups.new(name="_dec")
        g.add([i for i, x in enumerate(on) if x], 1.0, "REPLACE")
        g.add([i for i, x in enumerate(on) if not x], 0.0, "REPLACE")
        m = h.modifiers.new("dec", "DECIMATE")
        m.ratio, m.vertex_group, m.vertex_group_factor = (total - n * (1.0 - keep)) / total, "_dec", 4.0
        bpy.context.view_layer.objects.active = h
        while h.modifiers[0].name != "dec":
            bpy.ops.object.modifier_move_up(modifier="dec")
        bpy.ops.object.modifier_apply(modifier="dec")
        g = h.vertex_groups["_dec"]                           # (the one above went with the old mesh)
        held = sum(1 for v in me.vertices if not any(x.group == g.index and x.weight > 0.0 for x in v.groups))
        h.vertex_groups.remove(g)
        assert held == seen, "the collapse took %d of the %d vertices that are seen" % (seen - held, seen)
        me.calc_loop_triangles()
    print("FOE skin: %d triangles, %d of them under cloth > %d (%d left)" % (total, n, round(n * keep) if keep < 0.999 else n, len(me.loop_triangles)))


def claws(arm, tmp, length):
    """Horn claws on the finger ends: the old kit's claw (tools/blender/aaa/live_kit.py), set on this rig's last finger bones."""
    sys.path.insert(0, os.path.join(HERE, "aaa"))
    import live_kit as K
    J, tips = {}, {}
    for s in "lr":
        for f, n in enumerate(("thumb", "index", "middle", "ring", "pinky"), 1):
            b = arm.data.bones["%s_03_%s" % (n, s)]
            J["%s-finger-%d-3" % (s, f)], J["%s-finger-%d-4" % (s, f)] = b.head_local.copy(), b.tail_local.copy()
            tips[b.name] = b.tail_local.copy()
    K.joints_v = lambda _prefix: J
    o = K.claws("FOE", length)
    # the kit's claw is an open horn begun 4 mm inside the finger's end, as wide there as a thin finger or wider: on a finger
    # end that keeps its round (14 Dec) the rim stood half clear of the skin and showed the horn's inside. Sunk 6 mm further
    # in and capped, the flat cap's edge still stood out of the finger's back, a faceted wedge on the nail (15 Dec: the bone
    # runs nearer the finger's back than its pad). Now the horn's root is fitted to the finger it grows from: the rim goes
    # 4 mm further in, to where the finger is whole, and is drawn in under the skin all round (0.8 mm under, by a ray from
    # the bone out to the skin each way); no ring further out is wider than nine tenths of the finger there, so the horn
    # stays under the finger's back and sides; and the root ends in a point 5 mm behind the rim. The horn leaves the skin
    # only where the finger's end rounds off, and steeply: no edge of its own shows, and no ragged line along the finger.
    worn = [x for x in bpy.data.objects if x.type == "MESH" and x is not o and "index_03_l" in x.vertex_groups]
    flesh = max(worn, key=lambda x: len(x.data.vertices)) if worn else None                # (the body: the most of what the finger bones move)
    bvh = BVHTree.FromPolygons([v.co for v in flesh.data.vertices], [p.vertices[:] for p in flesh.data.polygons]) if flesh else None
    bm = bmesh.new()
    bm.from_mesh(o.data)
    rim = [e for e in bm.edges if e.is_boundary]
    of = {v: min(tips, key=lambda k: (tips[k] - v.co).length_squared) for e in rim for v in e.verts}
    end, under, slimmed = {}, 0, 0
    for n in set(of.values()):
        b, vs = arm.data.bones[n], [v for v in of if of[v] == n]
        d = (b.tail_local - b.head_local).normalized()
        c = sum((v.co for v in vs), Vector()) / len(vs) - d * 0.004
        most = {}                                                    # a rim vertex: how wide its side of the horn may be (the skin there)
        for v in vs:
            v.co -= d * 0.004
            w = v.co - c
            hit = bvh.ray_cast(c, w.normalized(), 0.02)[0] if bvh else None
            if hit is not None:
                most[v] = (hit - c).length
                if most[v] - 0.0008 < w.length:
                    v.co, under = c + w.normalized() * max(most[v] - 0.0008, 0.0005), under + 1
        ring, was, col = set(vs), set(), {v: v for v in vs}          # ring by ring out to the tip, each vertex by the rim's it stands over
        while True:
            col = {next(x for x in (e.other_vert(u) for e in u.link_edges) if x not in ring and x not in was): v for u, v in col.items()}
            if len(col) < len(vs):                                   # (the tip: one vertex over them all)
                break
            mid = sum((u.co for u in col), Vector()) / len(col)
            for u, v in col.items():
                if v in most and most[v] * 0.9 < (u.co - mid).length:
                    u.co, slimmed = mid + (u.co - mid).normalized() * (most[v] * 0.9), slimmed + 1
            ring, was = set(col), ring
        end[n] = bm.verts.new(c - d * 0.005)
    for e in rim:
        bm.faces.new((e.verts[0], e.verts[1], end[of[e.verts[0]]])).smooth = True
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    bm.free()
    print("FOE claws: %d roots in %s, %d of their %d rim vertices drawn in under the skin, %d further out drawn in to the finger's width" % (
        len(end), flesh.name if flesh else "nothing", under, len(of), slimmed))
    for n in tips:
        o.vertex_groups.new(name=n)
    for v in o.data.vertices:
        o.vertex_groups[min(tips, key=lambda k: (tips[k] - v.co).length_squared)].add([v.index], 1.0, "REPLACE")
    o.data.uv_layers.new()
    o.parent = arm
    o.modifiers.new("Armature", "ARMATURE").object = arm
    material(o, "Claws", tmp, flat((0.1, 0.085, 0.07)), flat((0.5, 0.5, 1.0)), flat((1.0, 0.35, 0.0)))
    o.name = o.data.name = "G_Claws"
    return o


def ground(arm, objs, most=0.04):
    """The soles on the floor, the Root left at the origin. `most`: SPEC "soles" (optional), for a kind MakeHuman stands
    further off the floor than that (the Gaunt's drawn-out legs reach 0.13 m under it)."""
    dz = -min(v.co.z for v in objs[0].data.vertices)
    assert abs(dz) < most, "the body's soles are %.3f m off the floor: its feet are gone?" % -dz
    for o in objs:
        o.data.transform(Matrix.Translation((0.0, 0.0, dz)))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for b in arm.data.edit_bones:
        if b.name != "Root":
            b.head.z += dz
            b.tail.z += dz
    bpy.ops.object.mode_set(mode="OBJECT")


def save_props(kind, names, src=None):
    """The kind's hard props out of its old model, each with where its bones stood (so they sit on the new body's), and
    the old rig's own extra bones (Prop_*, Cloth_*: the game's sockets and swinging parts) with their parents."""
    bpy.ops.import_scene.gltf(filepath=src or os.path.join(F.OUT, kind + ".glb"))
    old = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    at = old.matrix_world
    extra = [[b.name, b.parent.name, list(at @ b.head_local), list(at @ b.tail_local), list(at @ b.parent.head_local)]
             for b in old.data.bones if b.name.startswith(("Prop_", "Cloth_"))]      # (parents first: Blender lists them so)
    keep = []
    tmp = os.path.join(bpy.app.tempdir, "props_" + kind)
    os.makedirs(tmp, exist_ok=True)
    for o in bpy.data.objects:
        base = o.name.split(".")[0]
        if o.type != "MESH" or base not in names:
            continue
        o["heads"] = json.dumps({g.name: list(old.matrix_world @ old.data.bones[g.name].head_local)
                                 for g in o.vertex_groups if g.name in old.data.bones})
        o["bones"] = json.dumps(extra)
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        o.data.transform(mw)
        for m in list(o.modifiers):
            o.modifiers.remove(m)
        o.name = base
        for mat in o.data.materials:
            for n in mat.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and n.image.size[0] > 1024:
                    n.image.scale(1024, 1024)
                    n.image.filepath_raw = os.path.join(tmp, bpy.path.clean_name(n.image.name) + ".png")
                    n.image.file_format = "PNG"
                    n.image.save()
                    n.image.pack()
        keep.append(o)
    assert len(keep) == len(set(names)), "this %s.glb is not the old model (or a name is wrong): have %s, old model has %s" % (
        kind, [o.name for o in keep], sorted(o.name.split(".")[0] for o in bpy.data.objects if o.type == "MESH"))
    os.makedirs(PROPS, exist_ok=True)
    bpy.data.libraries.write(os.path.join(PROPS, kind + ".blend"), set(keep), fake_user=True)
    print("FOE props %s: %s" % (kind, ", ".join(o.name for o in keep)))


def ease_normals(o, rounds=2, below=None):
    """A garment sculpted in folds one or two triangles wide has vertex normals 50 to 100 degrees apart along an edge
    (the robe: a tenth of its edges over 50): every long triangle shades a different way, the pale vertical streaks and the
    dark facets of the 10 Dec critique (S2-18). The normals are the area-weighted ones eased over the neighbouring places
    (the scraps of a glTF count as one place), `rounds` times; the silhouette keeps every fold, the light no longer breaks on them."""
    me = o.data
    co = np.array([v.co for v in me.vertices], np.float64)
    key = {}
    pid = np.array([key.setdefault(tuple(np.round(c, 4)), len(key)) for c in co])
    nrm, nb = np.zeros((len(key), 3)), [set() for _ in key]
    for p in me.polygons:
        vs = [pid[v] for v in p.vertices]
        a = co[p.vertices[0]]
        for k in range(1, len(vs) - 1):
            n = np.cross(co[p.vertices[k]] - a, co[p.vertices[k + 1]] - a)
            for i in (vs[0], vs[k], vs[k + 1]):
                nrm[i] += n
        for x, y in zip(vs, vs[1:] + vs[:1]):
            nb[x].add(y)
            nb[y].add(x)
    unit = lambda n: n / np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]
    nrm = unit(nrm)
    raw = nrm
    for _ in range(rounds):
        nrm = unit(nrm + np.array([nrm[list(n)].mean(0) if n else (0.0, 0.0, 0.0) for n in nb]))
    if below is not None:                                  # (below: only the places lower than that; above it the normals stay the surface's own: a face is not eased)
        z = np.zeros(len(key))
        z[pid] = co[:, 2]
        nrm = np.where((z < below)[:, None], nrm, raw)
    for p in me.polygons:
        p.use_smooth = True
    for e in me.edges:
        e.use_edge_sharp = False
    me.normals_split_custom_set_from_vertices([tuple(nrm[i]) for i in pid])


def ease_webs(h, rounds=6):
    """The skin round each thumb's root eased once the body rests as the clips do (rest_pose): MakeHuman's thumb lies half
    closed beside the palm, the library's stands well out of it, and the skin the hand and the thumb's first bone share
    folded there into a step and a square tab (linear skinning; plain to see since the hands keep every triangle, 14 Dec).
    Each of those places and the two rings round them goes halfway to the mean of its neighbours, `rounds` times (a place:
    the vertices at one position, as in ease_normals); the skin outside stays where it is."""
    me = h.data
    name = {g.index: g.name for g in h.vertex_groups}
    co = np.array([v.co for v in me.vertices], np.float64)
    key = {}
    pid = np.array([key.setdefault(tuple(np.round(c, 4)), len(key)) for c in co])
    on = np.zeros(len(key), bool)
    for v in me.vertices:
        w = {name[g.group]: g.weight for g in v.groups}
        on[pid[v.index]] |= any(w.get(s + "ThumbMetacarpal", 0.0) > 0.05 and w.get(s + "Hand", 0.0) > 0.05 for s in ("Left", "Right"))
    ea, eb = (pid[np.array([e.vertices[k] for e in me.edges], np.int64)] for k in (0, 1))
    for _ in range(2):
        near = on.copy()
        np.logical_or.at(near, ea, on[eb])
        np.logical_or.at(near, eb, on[ea])
        on = near
    at = np.zeros((len(key), 3))
    at[pid] = co
    n = np.zeros(len(key))
    np.add.at(n, ea, 1.0)
    np.add.at(n, eb, 1.0)
    for _ in range(rounds):
        total = np.zeros_like(at)
        np.add.at(total, ea, at[eb])
        np.add.at(total, eb, at[ea])
        at[on] = 0.5 * at[on] + 0.5 * total[on] / n[on, None]
    me.vertices.foreach_set("co", at[pid].ravel())
    me.update()
    print("FOE thumb webs eased: %d places" % on.sum())


def outward(o):
    """A prop out of an old glTF can be inside out (a staff, a rib, a spade: every closed piece wound and shaded inward, the
    engine's double-sided material turning its shading back by luck, a shadow and the model audit seeing a back face).
    Each closed piece (faces joined at the same place; the scraps of a glTF count as one) of negative volume is flipped,
    its custom normals with it."""
    me = o.data
    key, root = {}, list(range(len(me.vertices)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for v in me.vertices:
        root[find(v.index)] = find(key.setdefault((round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4)), v.index))
    edge, up = {}, list(range(len(me.polygons)))

    def top(i):
        while up[i] != i:
            up[i] = up[up[i]]
            i = up[i]
        return i
    for p in me.polygons:
        vs = [find(v) for v in p.vertices]
        for a, b in zip(vs, vs[1:] + vs[:1]):
            edge.setdefault((min(a, b), max(a, b)), []).append(p.index)
    for ps in edge.values():
        for q in ps[1:]:
            up[top(q)] = top(ps[0])
    pieces = {}
    for p in me.polygons:
        pieces.setdefault(top(p.index), []).append(p)
    leaky = {top(ps[0]) for ps in edge.values() if len(ps) != 2}
    flip = []
    for r, ps in pieces.items():
        if r in leaky:
            continue
        c = me.vertices[ps[0].vertices[0]].co
        vol = 0.0
        for p in ps:
            vs = [me.vertices[i].co - c for i in p.vertices]
            vol += sum(vs[0].dot(vs[k].cross(vs[k + 1])) for k in range(1, len(vs) - 1))
        if vol < 0.0:
            flip += [p.index for p in ps]
    if not flip:
        return
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    bpy.ops.mesh.select_all(action="DESELECT")
    bm = bmesh.from_edit_mesh(me)
    bm.faces.ensure_lookup_table()
    for i in flip:
        bm.faces[i].select_set(True)
    bmesh.update_edit_mesh(me)
    bpy.ops.mesh.flip_normals()                            # (the operator turns the custom normals too)
    bpy.ops.object.mode_set(mode="OBJECT")
    print("FOE %s was inside out: %d of %d faces turned" % (o.name, len(flip), len(me.polygons)))


def props(arm, kind, names):
    """Each prop on the new body: every vertex moves as far as the bone that holds it did."""
    with bpy.data.libraries.load(os.path.join(PROPS, kind + ".blend")) as (frm, to):
        to.objects = [n for n in frm.objects if n in names]
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    # SPEC "prop_ref" (optional): a bone both rigs set at the same joint (Hips, Neck). Every prop and Prop_ bone then moves
    # as far as that one bone did: the old rig's Chest and UpperChest stood 0.1 and 0.15 m above this rig's, so what hung
    # on them dropped that far (a throat cradle on the breast) and a strap across two bones was sheared
    ref = importlib.import_module("aaa_foes." + kind).SPEC.get("prop_ref")
    move = eb[ref].head - Vector({k: v for o in to.objects for k, v in json.loads(o["heads"]).items()}[ref]) if ref else None
    for name, parent, head, tail, phead in json.loads(to.objects[0]["bones"]) if to.objects else []:
        b = eb.new(name)                                   # where it stood from its parent, on this body's parent
        b.parent = eb[parent]
        b.head = Vector(head) + move if ref else eb[parent].head + Vector(head) - Vector(phead)
        b.tail = b.head + Vector(tail) - Vector(head)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in to.objects:
        arm.users_collection[0].objects.link(o)
        heads = json.loads(o["heads"])
        names = {g.index: g.name for g in o.vertex_groups}
        for v in o.data.vertices:
            n = names[max(v.groups, key=lambda g: g.weight).group]
            if ref or n in arm.data.bones:                 # (a part on a bone this rig lacks stays put: its kind's gear() deals with it)
                v.co += move if ref else arm.data.bones[n].head_local - Vector(heads[n])
        o.parent = arm
        o.modifiers.new("Armature", "ARMATURE").object = arm
        outward(o)
    return list(to.objects)


def rest_pose(arm, objs):
    """The body let into the pose every shared clip is keyed from (aaa/skeleton.py: arms straight and 45 degrees down, hands
    flat, palms down, the knuckles' line forward). MakeHuman rests with the forearms 46 degrees forward and the fingers half
    closed, and the game's retarget takes a model's rest for the library's own: every clip bent the elbows that much
    further (a guard stood with its hands by its ears, its weapon lying along an open hand). A hand that holds a Prop_
    bone rests as a fist round it (ClipRig keeps those fingers at rest, so a kind's script must not curl them again:
    AaaGrip with curl 0, the Pilgrim), and what rides that bone keeps the way it was built, shaft forward or upright
    through a palm-down fist: it moves to the new fist, it does not turn with the hand. A prop on a Prop_hand_* bone was
    built round the OLD hand's fist: if its shaft (its longest mesh's long axis) runs more than SEAT_TILT off the new
    fist's axis (forward), or passes further than SEAT_OFF from the fist's hollow, it is turned that far onto the axis
    and that point of the shaft put through the hollow (what a spec did by hand: bulwark._grip); every prop on that
    bone and the bone itself move with it. The other hands are closed by the clips."""
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    pb = arm.pose.bones
    back = Vector((0.0, 1.0, 0.0))

    def turn(name, rot):                                   # about the bone's own head, in the armature's space
        h = pb[name].head.copy()
        pb[name].matrix = Matrix.Translation(h) @ rot.to_matrix().to_4x4() @ Matrix.Translation(-h) @ pb[name].matrix
        bpy.context.view_layer.update()

    def aim(name, to, nxt=None):
        turn(name, ((pb[nxt].head if nxt else pb[name].tail) - pb[name].head).rotation_difference(to))

    def grip(s):                                           # the middle of the closed fist (aaa_chars/robed.grip)
        e, h, m = (pb[s + n].head.copy() for n in ("LowerArm", "Hand", "MiddleProximal"))
        a = (m - e).normalized()
        return h.lerp(m, 0.72) + (a.cross(back) if s == "Right" else back.cross(a)).normalized() * 0.024

    held = {s: [b.name for b in arm.data.bones[s + "Hand"].children_recursive if not b.name.startswith(s)] for s in ("Left", "Right")}
    was = {s: grip(s) for s in held}
    rest = {n: arm.data.bones[n].matrix_local.copy() for s in held for n in held[s]}
    rode = []                                              # (a mesh wholly on a hand's Prop_ bones, the side, its vertices)
    for o in objs:
        lead = {o.vertex_groups[max(v.groups, key=lambda g: g.weight).group].name for v in o.data.vertices if v.groups}
        rode += [(o, s, [v.co.copy() for v in o.data.vertices], lead) for s in held if lead and lead <= set(held[s])]
    for s, x in (("Left", 1.0), ("Right", -1.0)):
        down, fw = Vector((x * 0.7071, 0.0, -0.7071)), Vector((0.0, -1.0, 0.0))
        palm = down.cross(fw) * x
        bend = math.degrees((pb[s + "Hand"].head - pb[s + "LowerArm"].head).angle(down))
        aim(s + "LowerArm", down, s + "Hand")
        aim(s + "Hand", down, s + "MiddleProximal")
        k = pb[s + "IndexProximal"].head - pb[s + "LittleProximal"].head
        roll = (k - k.project(down)).rotation_difference(fw)
        turn(s + "Hand", roll)
        print("FOE rest %s: forearm %.0f deg, wrist roll %.0f deg" % (s, bend, math.degrees(roll.angle)))
        fist = bool(held[s])
        for f in ("Index", "Middle", "Ring", "Little"):
            at = 0.0
            for seg, nxt, curl in (("Proximal", "Intermediate", 65.0), ("Intermediate", "Distal", 76.0), ("Distal", None, 50.0)):
                at += math.radians(curl) if fist else 0.0
                aim(s + f + seg, down * math.cos(at) + palm * math.sin(at), s + f + nxt if nxt else None)
        # a fist's thumb closes over the shaft (9 Dec: MakeHuman's stood straight out past the fist); weights of down, palm, fw
        ways = ((0.3, 0.95, 0.2), (0.95, 0.3, -0.1), (0.9, -0.45, -0.2)) if fist else ((0.5, 0.0, 1.0),) * 3
        for (seg, nxt), w in zip((("Metacarpal", "Proximal"), ("Proximal", "Distal"), ("Distal", None)), ways):
            aim(s + "Thumb" + seg, (down * w[0] + palm * w[1] + fw * w[2]).normalized(), s + "Thumb" + nxt if nxt else None)
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in objs:                                         # the meshes take the pose, then it is the rest
        for m in [m for m in o.modifiers if m.type == "ARMATURE"]:
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_apply(modifier=m.name)
        o.modifiers.new("Armature", "ARMATURE").object = arm
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.armature_apply()
    bpy.context.view_layer.update()
    move = {s: Matrix.Translation(grip(s) - was[s]) for s in held}      # to the modelled fist's hollow
    seat = {s: _seat(s, [cos for _o, side, cos, lead in rode if side == s and all(n.startswith("Prop_hand") for n in lead)],
                     was[s], grip(s), move[s]) for s in held}
    bpy.ops.object.mode_set(mode="EDIT")
    for s in held:
        for n in held[s]:
            arm.data.edit_bones[n].matrix = (seat[s] if n.startswith("Prop_hand") else move[s]) @ rest[n]
    bpy.ops.object.mode_set(mode="OBJECT")
    for o, s, cos, lead in rode:
        m = seat[s] if all(n.startswith("Prop_hand") for n in lead) else move[s]
        for v, c in zip(o.data.vertices, cos):
            v.co = m @ c


SEAT_TILT, SEAT_OFF = math.radians(25.0), 0.012


def _seat(side, shapes, was, grip, move):
    """How a hand's Prop_hand_* props move into the new fist (rest_pose): `move` (to the hollow, as built) when the longest
    one's shaft already runs within SEAT_TILT of the fist's axis and within SEAT_OFF of its hollow `was`; else turned onto
    the axis by what it lacks and its nearest point to `was` put at the new hollow `grip`."""
    if not shapes:
        return move
    P = max((np.array([c[:] for c in cs]) for cs in shapes), key=lambda a: float(np.ptp(a, 0).max()))
    mid = P.mean(0)
    d = Vector(np.linalg.svd(P - mid, full_matrices=False)[2][0])
    fw = Vector((0.0, -1.0, 0.0))                          # the fist's axis: rest_pose rolls the knuckles' line onto it
    if d.dot(fw) < 0.0:
        d = -d
    at = Vector(mid) + d * d.dot(was - Vector(mid))
    off, tilt = (was - at).length, d.angle(fw)
    print("FOE seat %s: shaft %.0f deg off the fist's axis, %.1f cm from its hollow" % (side, math.degrees(tilt), off * 100.0))
    if tilt <= SEAT_TILT and off <= SEAT_OFF:
        return move
    k = max(0.0, tilt - SEAT_TILT) / max(tilt, 1e-6)
    turn = Quaternion(d.cross(fw).normalized(), tilt * k) if k > 0.0 else Quaternion()
    return Matrix.Translation(grip) @ turn.to_matrix().to_4x4() @ Matrix.Translation(-at)


def build(kind, tmp):
    mod = importlib.import_module("aaa_foes." + kind)
    spec = mod.SPEC
    rec = importlib.import_module("aaa_chars." + kind)
    HumanService, TargetService, LocationService = F.mpfb()
    user = LocationService.get_user_data()
    md = TargetService.get_default_macro_info_dict()
    md.update(rec.MACRO)
    h = HumanService.create_human(macro_detail_dict=md, scale=0.1)
    tdir = LocationService.get_mpfb_data("targets")
    for k, v in rec.TARGETS.items():
        if os.path.exists(os.path.join(tdir, k + ".target.gz")):
            TargetService.load_target(h, os.path.join(tdir, k + ".target.gz"), weight=v)
    TargetService.bake_targets(h)
    HumanService.set_character_skin(F.asset(user, "skins", spec["skin"], ".mhmat"), h, skin_type="GAMEENGINE")
    HumanService.add_builtin_rig(h, "game_engine", import_weights=True)
    arm = h.parent
    F.face_bones(h, arm, LocationService.get_mpfb_data(""))
    eyes = HumanService.add_mhclo_asset(F.asset(user, "eyes", "low-poly"), h, asset_type="Eyes", subdiv_levels=0)
    teeth = HumanService.add_mhclo_asset(F.asset(user, "teeth", "teeth_base"), h, asset_type="Teeth", subdiv_levels=0)
    worn = [(p, HumanService.add_mhclo_asset(F.asset(user, "clothes", p[1]), h, asset_type="Clothes", subdiv_levels=0))
            for p in spec["pieces"]]
    F.keep_body(h)
    bones = {b.name for b in arm.data.bones}
    P = {b.name: b.head_local.copy() for b in arm.data.bones}
    top = max(v.co.z for v in h.data.vertices)
    objs = [h, eyes, teeth]
    for i, ((name, _a, ratio, colour, flags, cut), o) in enumerate(worn):
        F.strip(o, bones)
        if hasattr(mod, "fit"):
            mod.fit(name, o, P)
        if "skirt" in flags:
            F.skirt_weights(o, P["thigh_l"].z, spec.get("skirt_half", 0.10))
        if "head" in flags:
            F.follow_head(o, arm)
            F.open_hood(o, P["lid_l"], top, *spec.get("hood", (0.6, 0.7)), skin=h, head_z=P["head"].z)
        zc = P[cut[0]].z + cut[1] if cut else None
        if zc is not None:
            crop(o, zc - 0.14)
        if "hide" in flags:
            hide_under(h, (zc or 0.0) + 0.3, max(v.co.z for v in o.data.vertices) - 0.05, ("pelvis", "Root", "thigh_l", "thigh_r"))
        F.decimate(o, ratio)
        paint_cloth(o, name, colour, zc, tmp, 7.0 * (i + 1))
        o.name = o.data.name = "G_" + name
        objs.append(o)
    for o in (h, eyes, teeth):
        F.strip(o, bones)
    if hasattr(mod, "cut"):
        mod.cut(h, P)
    covered = posmap(h, 2048)[1]
    for _ in range(7):                                             # (less the ring posmap bled past each island's edge)
        covered = covered & np.roll(covered, 1, 0) & np.roll(covered, -1, 0) & np.roll(covered, 1, 1) & np.roll(covered, -1, 1)
    # the clearance pass (_clear.relieve, below) reads the legs as it was tuned on them: the body thinned all over, as every
    # foe's was until 14 Dec (a few hundred leg vertices). On every vertex of MakeHuman's legs the same pass asked for cloth
    # at the mesh's unseen lower edge and over thighs gear() takes out afterwards, and flared the Pilgrim's habit 13 cm forward
    sparse = None
    if spec.get("clear"):
        sparse = h.copy()
        sparse.data = h.data.copy()
        h.users_collection[0].objects.link(sparse)
        if hasattr(mod, "sparse"):
            mod.sparse(sparse)
        else:
            F.decimate(sparse, spec["body"], F.BODY_KEEP + tuple(spec.get("keep", ())), 0.35)
    thin(h, under_cloth(h, [o for _p, o in worn]), spec["body"])
    F.decimate(teeth, 0.12)
    paint_skin(h, arm, spec, P, tmp, getattr(mod, "skin", None), valid=covered)
    # the eyes: the picture gone dark and bloodshot, every coloured part of it (iris and pupil) lit
    eye = pixels(bpy.data.images.load(os.path.join(user, "eyes", "materials", F.EYES + "_eye.png")), 256)
    lit = smooth(0.78, 0.6, eye[..., :3] @ LUM)[..., None]
    if "eyes" in spec:                                     # (a kind whose lit eyes burnt over its whole face at night: the pupil left dark, the iris dimmed to spec["eyes"])
        lit = lit * smooth(0.08, 0.2, eye[..., :3] @ LUM)[..., None] * spec["eyes"]
    material(eyes, "Eyes", tmp, np.dstack([eye[..., :3] * np.array((0.3, 0.2, 0.17), np.float32), eye[..., 3]]), flat((0.5, 0.5, 1.0)),
             flat((1.0, 0.25, 0.0)), np.array(spec["glow"], np.float32) * lit)
    tp = pixels(pictures(teeth)[0], 256)
    material(teeth, "Teeth", tmp, tp[..., :3] * np.array((0.6, 0.52, 0.36), np.float32), flat((0.5, 0.5, 1.0)), flat((0.8, 0.62, 0.0)))     # (bone is matt: at 0.45 they read as glass)
    for o, n in ((h, "Body"), (eyes, "Eyes"), (teeth, "Teeth")):
        o.name = o.data.name = "G_" + n
    if spec.get("claws"):
        objs.append(claws(arm, tmp, spec["claws"]))
    ground(arm, objs + ([sparse] if sparse else []), spec.get("soles", 0.04))
    for b in arm.data.bones:
        b.name = F.BONES[b.name]
    arm.name = arm.data.name = "UmbralHumanoid"
    if spec.get("props"):
        objs += props(arm, kind, spec["props"])
    for n in spec.get("clear", ()):                        # the long cloths out of the legs' way (the shins came through a robe's back)
        clear, cloth, hip = importlib.import_module("aaa_foes._clear"), next(o for o in objs if o.name == n), arm.data.bones["LeftUpperLeg"].head_local.z - 0.02
        clear.relieve(kind, arm, sparse, cloth, 0.18, hip, margin=spec.get("clear_margin", 0.014), rounds=spec.get("clear_rounds", 6),
                      unders=[o for o in objs if o.name in spec.get("under", ())])
        for c in [cloth] + [o for o in objs if o.name in spec.get("under", ())]:      # (and the legs that are drawn, where they still stand through it or what is worn under it)
            clear.draw_in(kind, arm, h, c, 0.18, hip, solid(c, part=True), solid(c), deaths=c is not cloth or spec.get("clear_deaths", False))
    if sparse:
        bpy.data.objects.remove(sparse)
    if hasattr(mod, "gear"):
        objs = mod.gear(arm, objs) or objs
    importlib.import_module("aaa_foes._surfaces").apply(kind, objs, tmp)
    rest_pose(arm, objs)
    ease_webs(h)
    for o in objs:                                         # (the cloths of the kind's pieces; a prop keeps the normals it came with; the Bulwark's mail is its own)
        if kind != "bulwark" and o.name in ["G_" + p[0] for p in spec["pieces"]]:
            ease_normals(o)
        elif kind != "bulwark" and o is h:                 # (the skin thinned under cloth shades in facets where a stride shows it: eased once below the neck)
            ease_normals(o, 1, arm.data.bones["Neck"].head_local.z)
    print("FOE %s %.3f m: %s" % (kind, max(v.co.z for v in h.data.vertices), ", ".join(
        "%s %d" % (o.name, sum(len(p.vertices) - 2 for p in o.data.polygons)) for o in objs)))
    print("FOE heights: " + ", ".join("%s %.2f" % (k, P[k].z) for k in ("calf_l", "thigh_l", "pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head")))
    return arm, objs


# What Godot's texture importer is asked for each picture of a foe's glb (its scene importer writes them out beside the glb,
# <kind>_<picture>.webp). Left to itself it keeps them lossless: RGBA8 in video memory, 22 MB for one 2048 map with its
# mipmaps, 1.9 GB for the eleven kinds' 263 (14 Dec). Asked for here, as aaa_boss.py asks for the bosses': VRAM compression
# (BC1/BC3, or BC5 for a normal map: 0.5-1 byte a texel), mipmaps, and no side over TEXTURE_LIMIT, but for the skin's own
# 2048 pictures (TEXTURE_FULL: at 1024 a face lost its pores and fine creases in a close view, and the Bulwark's gauntlets
# are the hands' skin in iron; a kind's gear atlas and its cloths showed no loss).
TEXTURE_LIMIT = 1024
TEXTURE_FULL = ("Skin_", "Gauntlet")
TEXTURE_IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"
generator_parameters={
"md5": ""
}

[params]

compress/mode=2
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=%d
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=%d
detect_3d/compress_to=0
"""


def texture_imports(path, limit=TEXTURE_LIMIT):
    """An .import beside the glb at `path` for every picture it carries, under the name Godot's scene importer extracts it
    to (<glb>_<picture>.webp: gltf_document.cpp's naming), so the next `godot --import` compresses it for video memory.
    A picture that already has one keeps its [remap] (its uid, and the md5 the scene importer knows its bytes by: without
    that key it takes the file for someone else's and leaves it alone); only the lines above that differ are rewritten,
    and Godot imports a file again when its .import changed. A new picture gets the whole text, its md5 empty: the scene
    importer then writes the picture and imports it with these. Returns how many it wrote."""
    with open(path, "rb") as fh:
        b = fh.read()
    j = json.loads(b[20:20 + int.from_bytes(b[12:16], "little")])
    source = lambda t: t.get("extensions", {}).get("EXT_texture_webp", {}).get("source", t.get("source"))
    normals = {source(j["textures"][m["normalTexture"]["index"]]) for m in j.get("materials", ()) if "normalTexture" in m}
    used, wrote = set(), 0
    for i, im in enumerate(j.get("images", ())):
        name = re.sub(r'[:/\\?*"|%<>]', "_", os.path.splitext(os.path.basename(im.get("name", "")))[0]) or str(i)
        while name in used:
            name += "_%d" % i
        used.add(name)
        to = "%s_%s%s.import" % (os.path.splitext(path)[0], name, {"image/png": ".png", "image/jpeg": ".jpg"}.get(im.get("mimeType"), ".webp"))
        new = TEXTURE_IMPORT % (i in normals, 0 if name.startswith(TEXTURE_FULL) else limit)
        old = None
        if os.path.exists(to):
            with open(to) as fh:
                old = fh.read()
            want = dict(ln.split("=", 1) for ln in new.split("[params]")[1].split("\n") if ln.startswith(("compress/mode=", "compress/normal_map=", "mipmaps/generate=", "process/size_limit=", "detect_3d/compress_to=")))
            head, _, params = old.partition("[params]")
            new = head + "[params]" + "\n".join("%s=%s" % (ln.split("=", 1)[0], want[ln.split("=", 1)[0]]) if ln.split("=", 1)[0] in want else ln for ln in params.split("\n"))
        if new != old:
            with open(to + ".tmp", "w") as fh:
                fh.write(new)
            os.replace(to + ".tmp", to)
            wrote += 1
    return wrote


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    kind = a[a.index("--kind") + 1]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "--props" in a:
        save_props(kind, importlib.import_module("aaa_foes." + kind).SPEC["props"], a[a.index("--from") + 1] if "--from" in a else None)
        return
    tmp = os.path.join(bpy.app.tempdir, "foe_" + kind)
    os.makedirs(tmp, exist_ok=True)
    arm, objs = build(kind, tmp)
    if "--blend" in a:
        bpy.ops.wm.save_as_mainfile(filepath=a[a.index("--blend") + 1])
    bpy.ops.object.select_all(action="DESELECT")
    for o in [arm] + objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    path = a[a.index("--out") + 1] if "--out" in a else os.path.join(F.OUT, kind + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_skins=True, export_animations=False,
                              export_morph=False, export_apply=False, export_yup=True, export_tangents=True,
                              export_image_format="WEBP", export_image_quality=90)
    print("FOE exported %s %d KB" % (os.path.relpath(path, F.ROOT), os.path.getsize(path) // 1024))
    if os.path.abspath(path).startswith(F.ROOT + os.sep):               # (a test build outside the game has no importer to ask)
        print("FOE texture imports: %d written (VRAM compressed, at most %d px but the skin's)" % (texture_imports(path), TEXTURE_LIMIT))


if __name__ == "__main__":
    main()
