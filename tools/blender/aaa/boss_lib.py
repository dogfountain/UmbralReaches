"""The AAA boss kit (25 Nov): what a great one needs beyond the cast's kit (tools/blender/aaa/live_kit.py, used as is):
a body sized to the old model's height, bake-source materials with CC0 photoscanned detail adapted to our palette,
cloth draped by Blender's cloth sim and torn, hard-surface helpers, extra bones (Cloth_ chains, Prop_ sockets), chain
weights, hidden-body culling, a bake that carries real metallic and emission (ORM + emit), one GLB with the clips.

Every boss is a spec (tools/blender/aaa_bosses/<boss>.py) run stage by stage by tools/blender/aaa_boss.py under
tools/blender/run_guarded.sh (one stage a process, Cycles on the CPU). Objects are "<P>_<part>"; game copies "G_<part>".

Bake sources: every high part wears a material from `src_mat` whose nodes are tagged BK_COL (albedo), BK_ROUGH, BK_METAL,
BK_EMIT; `bake` routes each tag into an emission shader for its pass (one sample, exact), bakes the normal (sculpt + CC0
height + procedural bump) and the AO from the geometry, then packs ORM (R occlusion, G roughness, B metallic).
"""
import json
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

from aaa import live_kit as K

CC0 = os.environ.get("AAA_CC0", "")          # folder of the downloaded CC0 sets (outside the repo); "" = procedural only


# ------------------------------------------------------------------------------------------------------------------ body
def body(P, macro, targets, height):
    """K.body, then scaled uniformly so the crown is at `height` (metres); the joint landmarks scale with it."""
    h = K.body(P, macro, targets)
    zs = np.empty(len(h.data.vertices) * 3)
    h.data.vertices.foreach_get("co", zs)
    zs = zs.reshape(-1, 3)
    k = height / float(zs[:, 2].max())
    h.data.vertices.foreach_set("co", (zs * k).ravel())
    h.data.update()
    J = json.loads(h["joints"])
    h["joints"] = json.dumps({n: [c * k for c in v] for n, v in J.items()})
    h["aaa_scale"] = k
    return h


def verts(o):
    a = np.empty(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get("co", a)
    return a.reshape(-1, 3)


def set_verts(o, P):
    o.data.vertices.foreach_set("co", np.asarray(P, dtype=np.float64).ravel())
    o.data.update()


def normals(o):
    a = np.empty(len(o.data.vertices) * 3)
    o.data.vertices.foreach_get("normal", a)
    return a.reshape(-1, 3)


def g(d, s):
    return np.exp(-(d / s) ** 2)


def sm(a, b, t):
    x = np.clip((t - a) / (b - a), 0.0, 1.0)
    return x * x * (3 - 2 * x)


def seg(P, a, b):
    a, b = np.asarray(a), np.asarray(b)
    ab = b - a
    t = np.clip(((P - a) @ ab) / max(ab @ ab, 1e-9), 0.0, 1.0)
    return np.linalg.norm(P - (a + np.outer(t, ab)), axis=1), t


def obj(name, bm, smooth=True, coll=None):
    old = bpy.data.objects.get(name)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    (coll or bpy.context.scene.collection).objects.link(o)
    for p in me.polygons:
        p.use_smooth = smooth
    return o


def apply_all(o):
    bpy.context.view_layer.objects.active = o
    for x in bpy.context.selected_objects:
        x.select_set(False)
    o.select_set(True)
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


def join(objs, name):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = o.data.name = name
    return o


def transform(o, M):
    o.data.transform(M)
    o.data.update()


# ------------------------------------------------------------------------------------------------------------ materials
def cc0_maps(name):
    """{color, rough, height, normal} paths of a downloaded ambientCG set (<AAA_CC0>/<name>/<name>_1K-JPG_*.jpg)."""
    d = os.path.join(CC0, name)
    if not CC0 or not os.path.isdir(d):
        return {}
    out = {}
    for f in os.listdir(d):
        lf = f.lower()
        p = os.path.join(d, f)
        if lf.endswith("_color.jpg"):
            out["color"] = p
        elif lf.endswith("_roughness.jpg"):
            out["rough"] = p
        elif lf.endswith("_displacement.jpg"):
            out["height"] = p
        elif lf.endswith("_normalgl.jpg"):
            out["normal"] = p
    return out


def _img(nt, path, data, coord, blend=0.3):
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = bpy.data.images.load(path, check_existing=True)
    if data:
        t.image.colorspace_settings.name = "Non-Color"
    t.projection = "BOX"
    t.projection_blend = blend
    nt.links.new(coord, t.inputs["Vector"])
    return t


def src_mat(name, dark, light, nscale=8.0, rough=(0.55, 0.85), metal=0.0, cc0=None, cc0_scale=3.0, cc0_detail=0.7,
            bump=0.5, bump_dist=0.004, emit=None, emit_mask=None, wear=None, wear_amt=0.6, grime=(0.05, 0.45),
            band=None, sss=0.0, fine=0.25, streak=0.0, hem=None):
    """A bake-source material: our palette (dark..light by noise), CC0 photoscanned detail as luminance and height
    (adapted to the palette, never its own colour), cavity grime from AO, edge wear from pointiness, an optional band
    (an attribute "band" 0..1: trims, embroidery: band = (colour, metal, rough, pattern scale)), an optional emission
    (emit = (colour, strength); emit_mask = ("attr", name) | ("crack", scale, width) | None for the whole part).
    streak: vertical grime streaks running down (rain, wax, blood). Nodes tagged BK_COL/BK_ROUGH/BK_METAL/BK_EMIT."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)      # rebuilt in place: parts keep wearing it
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    L = nt.links.new
    N = nt.nodes.new
    out = N("ShaderNodeOutputMaterial")
    out.name = "BK_OUT"
    b = N("ShaderNodeBsdfPrincipled")
    b.name = "BK_BSDF"
    L(b.outputs[0], out.inputs[0])
    tc = N("ShaderNodeTexCoord")
    mp = N("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (cc0_scale, cc0_scale, cc0_scale)
    L(tc.outputs["Object"], mp.inputs["Vector"])
    # palette by large noise
    nz = N("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = nscale
    nz.inputs["Detail"].default_value = 6
    nz.inputs["Roughness"].default_value = 0.55
    L(tc.outputs["Object"], nz.inputs["Vector"])
    ramp = N("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.3
    ramp.color_ramp.elements[1].position = 0.72
    ramp.color_ramp.elements[0].color = (*dark, 1)
    ramp.color_ramp.elements[1].color = (*light, 1)
    L(nz.outputs["Fac"], ramp.inputs["Fac"])
    col = ramp.outputs["Color"]
    maps = cc0_maps(cc0) if cc0 else {}
    height = None
    rough_src = None
    if maps.get("color"):
        ci = _img(nt, maps["color"], False, mp.outputs["Vector"])
        bw = N("ShaderNodeRGBToBW")
        L(ci.outputs["Color"], bw.inputs[0])
        mr = N("ShaderNodeMapRange")
        mr.inputs["From Min"].default_value = 0.0
        mr.inputs["From Max"].default_value = 0.6
        mr.inputs["To Min"].default_value = 1.0 - cc0_detail
        mr.inputs["To Max"].default_value = 1.0 + cc0_detail
        L(bw.outputs[0], mr.inputs["Value"])
        mul = N("ShaderNodeMix")
        mul.data_type = "RGBA"
        mul.blend_type = "MULTIPLY"
        mul.inputs["Factor"].default_value = 1.0
        L(col, mul.inputs[6])
        L(mr.outputs["Result"], mul.inputs[7])
        col = mul.outputs[2]
    if maps.get("height"):
        height = _img(nt, maps["height"], True, mp.outputs["Vector"]).outputs["Color"]
    if maps.get("rough"):
        rough_src = _img(nt, maps["rough"], True, mp.outputs["Vector"]).outputs["Color"]
    # bands (trim, embroidery): an attribute 0..1 on the high mesh
    if band:
        bcol, bmetal, brough, bscale = band
        at = N("ShaderNodeAttribute")
        at.attribute_name = "band"
        # couched gold work: short laid threads in offset rows (a brick of thread), each row a little off in tone, a dark
        # stitch between; a slow wave breaks the rows into a running scroll
        wv = N("ShaderNodeTexBrick")
        wv.inputs["Scale"].default_value = bscale
        wv.inputs["Mortar Size"].default_value = 0.035
        wv.inputs["Brick Width"].default_value = 0.9
        wv.inputs["Row Height"].default_value = 0.22
        wv.inputs["Color1"].default_value = (1.0, 1.0, 1.0, 1)
        wv.inputs["Color2"].default_value = (0.78, 0.78, 0.78, 1)
        wv.inputs["Mortar"].default_value = (0.25, 0.25, 0.25, 1)
        sw = N("ShaderNodeTexWave")
        sw.inputs["Scale"].default_value = bscale * 0.08
        sw.inputs["Distortion"].default_value = 3.0
        L(tc.outputs["Object"], sw.inputs["Vector"])
        vm = N("ShaderNodeVectorMath")
        vm.operation = "ADD"
        L(tc.outputs["Object"], vm.inputs[0])
        L(sw.outputs["Color"], vm.inputs[1])
        L(vm.outputs[0], wv.inputs["Vector"])
        bw2 = N("ShaderNodeRGBToBW")
        L(wv.outputs["Color"], bw2.inputs[0])
        pat = N("ShaderNodeMapRange")
        pat.inputs["From Min"].default_value = 0.2
        pat.inputs["From Max"].default_value = 1.0
        pat.inputs["To Min"].default_value = 0.45
        pat.inputs["To Max"].default_value = 1.1
        L(bw2.outputs[0], pat.inputs["Value"])
        bc = N("ShaderNodeMix")
        bc.data_type = "RGBA"
        bc.blend_type = "MULTIPLY"
        bc.inputs["Factor"].default_value = 1.0
        bc.inputs[6].default_value = (*bcol, 1)
        L(pat.outputs["Result"], bc.inputs[7])
        mx = N("ShaderNodeMix")
        mx.data_type = "RGBA"
        L(at.outputs["Fac"], mx.inputs["Factor"])
        L(col, mx.inputs[6])
        L(bc.outputs[2], mx.inputs[7])
        col = mx.outputs[2]
        band_fac = at.outputs["Fac"]
    else:
        band_fac = None
    # streaks down the surface
    if streak > 0:
        st = N("ShaderNodeTexNoise")
        st.inputs["Scale"].default_value = 14.0
        st.inputs["Detail"].default_value = 3.0
        sc = N("ShaderNodeMapping")
        sc.inputs["Scale"].default_value = (5.0, 5.0, 0.25)
        L(tc.outputs["Object"], sc.inputs["Vector"])
        L(sc.outputs["Vector"], st.inputs["Vector"])
        sr = N("ShaderNodeMapRange")
        sr.inputs["From Min"].default_value = 0.45
        sr.inputs["From Max"].default_value = 0.7
        sr.inputs["To Min"].default_value = 1.0
        sr.inputs["To Max"].default_value = 1.0 - streak
        L(st.outputs["Fac"], sr.inputs["Value"])
        smul = N("ShaderNodeMix")
        smul.data_type = "RGBA"
        smul.blend_type = "MULTIPLY"
        smul.inputs["Factor"].default_value = 1.0
        L(col, smul.inputs[6])
        L(sr.outputs["Result"], smul.inputs[7])
        col = smul.outputs[2]
    # dirt rising from the ground (hem = (height m, colour)): ash, grave dust, mud on the low hems
    if hem:
        sx = N("ShaderNodeSeparateXYZ")
        L(tc.outputs["Object"], sx.inputs[0])
        hz = N("ShaderNodeMapRange")
        hz.inputs["From Min"].default_value = 0.0
        hz.inputs["From Max"].default_value = hem[0]
        hz.inputs["To Min"].default_value = 0.85
        hz.inputs["To Max"].default_value = 0.0
        L(sx.outputs["Z"], hz.inputs["Value"])
        hn = N("ShaderNodeTexNoise")
        hn.inputs["Scale"].default_value = 18.0
        L(tc.outputs["Object"], hn.inputs["Vector"])
        hm = N("ShaderNodeMath")
        hm.operation = "MULTIPLY"
        hm.use_clamp = True
        L(hz.outputs["Result"], hm.inputs[0])
        L(hn.outputs["Fac"], hm.inputs[1])
        hm2 = N("ShaderNodeMath")
        hm2.operation = "MULTIPLY"
        hm2.use_clamp = True
        L(hm.outputs[0], hm2.inputs[0])
        hm2.inputs[1].default_value = 1.8
        hx = N("ShaderNodeMix")
        hx.data_type = "RGBA"
        L(hm2.outputs[0], hx.inputs["Factor"])
        L(col, hx.inputs[6])
        hx.inputs[7].default_value = (*hem[1], 1)
        col = hx.outputs[2]
    # cavity grime
    if grime:
        ao = N("ShaderNodeAmbientOcclusion")
        ao.inputs["Distance"].default_value = grime[0]
        gr = N("ShaderNodeMapRange")
        gr.inputs["To Min"].default_value = grime[1]
        gr.inputs["To Max"].default_value = 1.0
        L(ao.outputs["AO"], gr.inputs["Value"])
        gm = N("ShaderNodeMix")
        gm.data_type = "RGBA"
        gm.blend_type = "MULTIPLY"
        gm.inputs["Factor"].default_value = 1.0
        L(col, gm.inputs[6])
        L(gr.outputs["Result"], gm.inputs[7])
        col = gm.outputs[2]
    # edge wear
    wear_fac = None
    if wear:
        geo = N("ShaderNodeNewGeometry")
        wr = N("ShaderNodeMapRange")
        wr.inputs["From Min"].default_value = 0.52
        wr.inputs["From Max"].default_value = 0.62
        L(geo.outputs["Pointiness"], wr.inputs["Value"])
        wn = N("ShaderNodeTexNoise")
        wn.inputs["Scale"].default_value = 60.0
        L(tc.outputs["Object"], wn.inputs["Vector"])
        wm = N("ShaderNodeMath")
        wm.operation = "MULTIPLY"
        L(wr.outputs["Result"], wm.inputs[0])
        L(wn.outputs["Fac"], wm.inputs[1])
        wk = N("ShaderNodeMath")
        wk.operation = "MULTIPLY"
        wk.use_clamp = True
        L(wm.outputs[0], wk.inputs[0])
        wk.inputs[1].default_value = 2.2 * wear_amt
        wx = N("ShaderNodeMix")
        wx.data_type = "RGBA"
        L(wk.outputs[0], wx.inputs["Factor"])
        L(col, wx.inputs[6])
        wx.inputs[7].default_value = (*wear, 1)
        col = wx.outputs[2]
        wear_fac = wk.outputs[0]
    fin = N("ShaderNodeMix")
    fin.data_type = "RGBA"
    fin.name = "BK_COL"
    fin.inputs["Factor"].default_value = 0.0
    L(col, fin.inputs[6])
    L(fin.outputs[2], b.inputs["Base Color"])
    # roughness
    rr = N("ShaderNodeMapRange")
    rr.inputs["To Min"].default_value = rough[0]
    rr.inputs["To Max"].default_value = rough[1]
    L(rough_src if rough_src is not None else nz.outputs["Fac"], rr.inputs["Value"])
    rcur = rr.outputs["Result"]
    if wear_fac is not None:
        rw = N("ShaderNodeMix")
        rw.data_type = "FLOAT"
        L(wear_fac, rw.inputs["Factor"])
        L(rcur, rw.inputs[2])
        rw.inputs[3].default_value = max(rough[0] - 0.25, 0.2)
        rcur = rw.outputs[0]
    if band_fac is not None:
        rb = N("ShaderNodeMix")
        rb.data_type = "FLOAT"
        L(band_fac, rb.inputs["Factor"])
        L(rcur, rb.inputs[2])
        rb.inputs[3].default_value = band[2]
        rcur = rb.outputs[0]
    rf = N("ShaderNodeMath")
    rf.operation = "ADD"
    rf.name = "BK_ROUGH"
    rf.inputs[1].default_value = 0.0
    L(rcur, rf.inputs[0])
    L(rf.outputs[0], b.inputs["Roughness"])
    # metal
    mv = N("ShaderNodeValue")
    mv.outputs[0].default_value = metal
    mcur = mv.outputs[0]
    if band_fac is not None:
        mb = N("ShaderNodeMix")
        mb.data_type = "FLOAT"
        L(band_fac, mb.inputs["Factor"])
        L(mcur, mb.inputs[2])
        mb.inputs[3].default_value = band[1]
        mcur = mb.outputs[0]
    mf = N("ShaderNodeMath")
    mf.operation = "ADD"
    mf.name = "BK_METAL"
    L(mcur, mf.inputs[0])
    mf.inputs[1].default_value = 0.0
    L(mf.outputs[0], b.inputs["Metallic"])
    # normal: CC0 height + fine procedural bump
    bn = None
    if height is not None and bump > 0:
        bn = N("ShaderNodeBump")
        bn.inputs["Strength"].default_value = bump
        bn.inputs["Distance"].default_value = bump_dist
        L(height, bn.inputs["Height"])
    if fine > 0:
        fz = N("ShaderNodeTexNoise")
        fz.inputs["Scale"].default_value = 140.0
        fz.inputs["Detail"].default_value = 4.0
        L(tc.outputs["Object"], fz.inputs["Vector"])
        b2 = N("ShaderNodeBump")
        b2.inputs["Strength"].default_value = fine
        b2.inputs["Distance"].default_value = 0.0015
        L(fz.outputs["Fac"], b2.inputs["Height"])
        if bn is not None:
            L(bn.outputs["Normal"], b2.inputs["Normal"])
        bn = b2
    if bn is not None:
        L(bn.outputs["Normal"], b.inputs["Normal"])
    # emission
    ec = N("ShaderNodeMix")
    ec.data_type = "RGBA"
    ec.name = "BK_EMIT"
    ec.inputs["Factor"].default_value = 0.0
    ec.inputs[6].default_value = (0, 0, 0, 1)
    if emit:
        ecol, estr = emit
        ec.inputs[7].default_value = (ecol[0] * estr, ecol[1] * estr, ecol[2] * estr, 1)
        if emit_mask is None:
            ec.inputs["Factor"].default_value = 1.0
        elif emit_mask[0] == "attr":
            ea = N("ShaderNodeAttribute")
            ea.attribute_name = emit_mask[1]
            L(ea.outputs["Fac"], ec.inputs["Factor"])
        elif emit_mask[0] == "crack":
            vo = N("ShaderNodeTexVoronoi")
            vo.feature = "DISTANCE_TO_EDGE"
            vo.inputs["Scale"].default_value = emit_mask[1]
            L(tc.outputs["Object"], vo.inputs["Vector"])
            cr = N("ShaderNodeMapRange")
            cr.inputs["From Min"].default_value = 0.0
            cr.inputs["From Max"].default_value = emit_mask[2]
            cr.inputs["To Min"].default_value = 1.0
            cr.inputs["To Max"].default_value = 0.0
            L(vo.outputs["Distance"], cr.inputs["Value"])
            cn = N("ShaderNodeTexNoise")
            cn.inputs["Scale"].default_value = 3.0
            L(tc.outputs["Object"], cn.inputs["Vector"])
            cm = N("ShaderNodeMapRange")
            cm.inputs["From Min"].default_value = 0.45
            cm.inputs["From Max"].default_value = 0.6
            L(cn.outputs["Fac"], cm.inputs["Value"])
            mm = N("ShaderNodeMath")
            mm.operation = "MULTIPLY"
            L(cr.outputs["Result"], mm.inputs[0])
            L(cm.outputs["Result"], mm.inputs[1])
            L(mm.outputs[0], ec.inputs["Factor"])
    b.inputs["Emission Strength"].default_value = 1.0
    L(ec.outputs[2], b.inputs["Emission Color"])
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (0.5, 0.2, 0.12)
        b.inputs["Subsurface Scale"].default_value = 0.01
    return m


def wear_mat(o, m):
    o.data.materials.clear()
    o.data.materials.append(m)


def attr(o, name, values):
    """A float point attribute on the mesh (band masks, emission masks)."""
    me = o.data
    a = me.attributes.get(name)
    if a:
        me.attributes.remove(a)
    a = me.attributes.new(name, "FLOAT", "POINT")
    a.data.foreach_set("value", np.asarray(values, dtype=np.float32))
    return a


def boundary_band(o, width):
    """0..1 per vertex: 1 on the mesh's open edges, falling to 0 `width` metres in (geodesic by edge walking)."""
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    import heapq
    dist = [1e9] * len(bm.verts)
    hq = []
    for e in bm.edges:
        if e.is_boundary:
            for v in e.verts:
                if dist[v.index] > 0:
                    dist[v.index] = 0.0
                    heapq.heappush(hq, (0.0, v.index))
    while hq:
        d, i = heapq.heappop(hq)
        if d > dist[i] or d > width:
            continue
        v = bm.verts[i]
        for e in v.link_edges:
            w = e.other_vert(v)
            nd = d + e.calc_length()
            if nd < dist[w.index]:
                dist[w.index] = nd
                heapq.heappush(hq, (nd, w.index))
    bm.free()
    d = np.array(dist)
    return np.clip(1.0 - d / width, 0.0, 1.0)


# ------------------------------------------------------------------------------------------------------------ cloth
def posed_collider(P, name, drop=36.0, inflate=0.0):
    """A copy of the body with the arms let down from the A-pose toward the sides (rotated `drop` degrees about each
    shoulder, blended in down the upper arm) and optionally inflated along its normals: capes and hoods are draped on the
    pose the fight shows, not over arms held out (and a sheet started over an A-pose arm starts inside it and explodes)."""
    J = K.joints_v(P)
    src = bpy.data.objects[P + "_Body"]
    o = src.copy()
    o.data = src.data.copy()
    o.name = o.data.name = name
    bpy.context.scene.collection.objects.link(o)
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    o.vertex_groups.clear()
    Pv = verts(o)
    out = Pv.copy()
    for sd, sx in (("l", 1.0), ("r", -1.0)):
        sh, hd = np.array(J[sd + "-shoulder"]), np.array(J[sd + "-hand"])
        d_arm, t = seg(Pv, sh, np.array(J[sd + "-finger-3-4"]))
        d_torso, _ = seg(Pv, np.array(J["pelvis"]), np.array(J["neck"]))
        arm = (d_arm < d_torso * 0.85) & (Pv[:, 0] * sx > abs(sh[0]) * 0.6)
        w = sm(0.0, 0.22, t) * arm
        ang = math.radians(drop) * sx
        R = np.array(Matrix.Rotation(-ang, 3, "Y"))
        rot = (Pv - sh) @ R.T + sh
        out = np.where(w[:, None] > 0, Pv + (rot - Pv) * w[:, None], out)
    set_verts(o, out)
    if inflate:
        o.data.update()
        set_verts(o, out + normals(o) * inflate)
    o.hide_render = True
    return o


def stretch(o, before):
    """The worst edge stretch of a sim against the mesh before it (1.0 = none): an exploded sim shows as 3+."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    worst, where, bad = 0.0, None, 0
    for e in bm.edges:
        a, b = e.verts
        l0 = np.linalg.norm(before[a.index] - before[b.index])
        if l0 > 1e-6:
            r = e.calc_length() / l0
            bad += r > 1.8
            if r > worst:
                worst, where = r, (a.co + b.co) * 0.5
    n = len(bm.edges)
    bm.free()
    print("AAA_BOSS stretch %s: worst %.2f at %s, %d of %d edges over 1.8x" % (o.name, worst, tuple(round(x, 2) for x in where) if where else None, bad, n))
    return worst


def relax_bad(o, before, thresh=1.6, iters=40):
    """A sim caught a few vertices (pinched between an arm and the hip): those on over-stretched edges and their ring are
    relaxed toward their neighbours until the cloth closes over the spot (no hole, no spike)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    bad = set()
    for e in bm.edges:
        a, b = e.verts
        l0 = np.linalg.norm(before[a.index] - before[b.index])
        if l0 > 1e-6 and e.calc_length() / l0 > thresh:
            bad |= {a.index, b.index}
    ring = set(bad)
    for _ in range(2):
        for i in list(ring):
            for e in bm.verts[i].link_edges:
                ring.add(e.other_vert(bm.verts[i]).index)
    for _ in range(iters):
        for i in ring:
            v = bm.verts[i]
            nb = [e.other_vert(v).co for e in v.link_edges]
            if nb:
                v.co = v.co * 0.3 + (sum(nb, Vector()) / len(nb)) * 0.7
    bm.to_mesh(o.data)
    bm.free()
    print("AAA_BOSS relaxed %d vertices of %s" % (len(ring), o.name))


def collider(o, thick=0.006, friction=6.0):
    if not any(m.type == "COLLISION" for m in o.modifiers):
        o.modifiers.new("collide", "COLLISION")
    o.collision.thickness_outer = thick
    o.collision.cloth_friction = friction


def uncollide(o):
    for m in list(o.modifiers):
        if m.type == "COLLISION":
            o.modifiers.remove(m)


def drape(o, pin_idx, frames=90, mass=0.4, tension=10.0, bending=0.1, self_col=False, air=2.0, pin_stiff=1.0,
          shrink=0.0, quality=8, gravity=None, colliders=None):
    """Blender's cloth sim on `o` (pinned vertices fixed), against every collider in the scene; applied."""
    scn = bpy.context.scene
    me = o.data
    before = verts(o)
    pin = o.vertex_groups.get("pin") or o.vertex_groups.new(name="pin")
    pin.add(list(pin_idx), 1.0, "REPLACE")
    cl = o.modifiers.new("cloth", "CLOTH")
    s = cl.settings
    s.quality = quality
    s.mass = mass
    s.tension_stiffness = tension
    s.compression_stiffness = tension * 0.5
    s.shear_stiffness = tension * 0.5
    s.bending_stiffness = bending
    s.air_damping = air
    s.vertex_group_mass = "pin"
    s.pin_stiffness = pin_stiff
    if shrink:
        s.shrink_min = shrink
    if gravity is not None:
        scn.gravity = gravity
    if colliders is not None:
        cc = bpy.data.collections.get("AAA_Colliders") or bpy.data.collections.new("AAA_Colliders")
        for x in list(cc.objects):
            cc.objects.unlink(x)
        for x in colliders:
            collider(x, x.get("col_thick", 0.006))
            if x.name not in cc.objects:
                cc.objects.link(x)
        cl.collision_settings.collection = cc
    cl.collision_settings.distance_min = 0.005
    cl.collision_settings.use_self_collision = self_col
    cl.collision_settings.self_distance_min = 0.004
    cl.point_cache.frame_start = 1
    cl.point_cache.frame_end = frames
    scn.frame_start = 1
    scn.frame_end = frames
    for f in range(1, frames + 1):
        scn.frame_set(f)
    bpy.context.view_layer.objects.active = o
    for x in bpy.context.selected_objects:
        x.select_set(False)
    o.select_set(True)
    bpy.ops.object.modifier_apply(modifier=cl.name)
    scn.frame_set(1)
    gp = o.vertex_groups.get("pin")
    if gp is not None:
        o.vertex_groups.remove(gp)
    scn.gravity = (0, 0, -9.81)
    st = stretch(o, before)
    if st > 1.8:
        relax_bad(o, before)
        st = stretch(o, before)
    print("AAA_BOSS drape %s: worst edge stretch %.2f" % (o.name, st))
    if st > 3.0:
        raise RuntimeError("cloth sim of %s exploded (an edge stretched %.1fx)" % (o.name, st))
    return o


def skirt(name, z_top, z_bottom, half_w, half_d, cy, flare=0.2, segs=80, rings=40, frames=120, colliders=None, bending=0.25,
          mass=0.55):
    """A flared skirt/robe tube from z_top to z_bottom (an ellipse half_w x half_d at the top, centred at y = cy), pinned
    round its top ring, draped by the cloth sim against `colliders` (self collision on)."""
    bm = bmesh.new()
    R = []
    for i in range(rings):
        t = i / (rings - 1)
        z = z_top + (z_bottom - z_top) * t
        a = half_w + flare * t ** 1.1
        b = half_d + flare * 0.85 * t ** 1.1
        R.append([bm.verts.new(Vector((a * math.sin(2 * math.pi * k / segs), cy - b * math.cos(2 * math.pi * k / segs), z)))
                  for k in range(segs)])
    for i in range(rings - 1):
        for k in range(segs):
            bm.faces.new((R[i][k], R[i][(k + 1) % segs], R[i + 1][(k + 1) % segs], R[i + 1][k]))
    o = obj(name, bm, smooth=False)
    drape(o, range(segs), frames=frames, mass=mass, tension=12, bending=bending, self_col=True, air=2.0, quality=10,
          colliders=colliders)
    return o


def tear(o, hem_axis=(0, 0, 1), depth=0.06, tatter=0.35, holes=0.0, seed=0.0, keep_top=0.06):
    """A ragged hem on the low end of `o` along `hem_axis` (faces below a noisy line removed, tatters left hanging) and
    worn holes (noise); the top `keep_top` metres stay whole."""
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    ax = Vector(hem_axis).normalized()
    hs = [v.co.dot(ax) for v in bm.verts]
    lo, hi = min(hs), max(hs)
    kill = []
    for f in bm.faces:
        c = f.calc_center_median()
        h = c.dot(ax)
        q = Vector((c.x * 3.1 + seed, c.y * 3.1, 0))
        line = lo + depth * (0.6 + 0.55 * noise.noise(q * 2.0) - 0.4 * abs(math.sin(c.x * 23.0 + c.y * 19.0 + seed)) ** 3)
        tat = noise.noise(Vector((c.x * 31.0 + seed, c.y * 31.0, 1.7))) > tatter
        if h < line and not (tat and h > lo + 0.004):
            kill.append(f)
        elif holes > 0 and h < hi - keep_top and noise.noise(Vector((c.x * 9.0, c.y * 9.0 + seed, h * 11.0))) > 0.62 - 0.08 * holes:
            kill.append(f)
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    # strip loose islands too small to matter (tatter crumbs)
    bm.to_mesh(me)
    bm.free()
    _drop_specks(o, 12)


def _drop_specks(o, min_faces):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    seen = set()
    kill = []
    for f in bm.faces:
        if f.index in seen:
            continue
        isl = [f]
        seen.add(f.index)
        stack = [f]
        while stack:
            x = stack.pop()
            for e in x.edges:
                for y in e.link_faces:
                    if y.index not in seen:
                        seen.add(y.index)
                        isl.append(y)
                        stack.append(y)
        if len(isl) < min_faces:
            kill += isl
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()


def thicken(o, t=0.006, sub=2, offset=1.0):
    """Cloth thickness (solidify, outward) and the high's subdivision; the game copy drops both (live_kit.game)."""
    for m in list(o.modifiers):
        if m.type in ("SOLIDIFY", "SUBSURF"):
            o.modifiers.remove(m)
    so = o.modifiers.new("solid", "SOLIDIFY")
    so.thickness = t
    so.offset = offset
    so.use_even_offset = False
    sb = o.modifiers.new("sub", "SUBSURF")
    sb.levels = 0
    sb.render_levels = sub
    for p in o.data.polygons:
        p.use_smooth = True


def folds(o, amp=0.008, scale=9.0, axis=(0, 0, 1), seed=0.0):
    """Long folds along `axis` (vertical drapery) as a normal displacement, on top of what the sim made."""
    P = verts(o)
    o.data.update()
    Nn = normals(o)
    ax = np.array(axis) / np.linalg.norm(axis)
    out = np.empty(len(P))
    for i, p in enumerate(P):
        q = Vector(p - ax * (p @ ax) * 0.85)
        out[i] = noise.noise(q * scale + Vector((seed, 0, 0)))
    set_verts(o, P + Nn * (amp * out)[:, None])


# ------------------------------------------------------------------------------------------------------- hard surface
def tube(bm, pts, radii, segs=10, cap=True, twist=0.0, prof=None):
    """A swept tube through `pts` (Vectors) with per-point radii; prof(k, segs) -> radius factor shapes the section."""
    rings = []
    n = len(pts)
    up0 = Vector((0, 0, 1))
    prev_side = None
    for i, p in enumerate(pts):
        d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        side = d.cross(up0) if prev_side is None else prev_side - d * prev_side.dot(d)
        if side.length < 1e-4:
            side = d.cross(Vector((1, 0, 0)))
        side.normalize()
        prev_side = side
        up = side.cross(d).normalized()
        r = radii[i] if hasattr(radii, "__len__") else radii
        ring = []
        for k in range(segs):
            a = 2 * math.pi * k / segs + twist * i
            f = prof(k, segs) if prof else 1.0
            ring.append(bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * r * f))
        rings.append(ring)
    for i in range(n - 1):
        for k in range(segs):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % segs], rings[i + 1][(k + 1) % segs], rings[i + 1][k]))
    if cap:
        for ring, rev in ((rings[0], True), (rings[-1], False)):
            c = bm.verts.new(sum((v.co for v in ring), Vector()) / len(ring))
            for k in range(segs):
                a, b = ring[k], ring[(k + 1) % segs]
                bm.faces.new((c, b, a) if rev else (c, a, b))
    return rings


def bevel(o, width=0.004, segs=2, angle=0.6):
    bv = o.modifiers.new("bevel", "BEVEL")
    bv.width = width
    bv.segments = segs
    bv.limit_method = "ANGLE"
    bv.angle_limit = angle
    bv.harden_normals = False
    return bv


def chip(o, amt=0.003, scale=40.0, seed=0.0):
    """Chips and dents on a hard part: a noisy inward displacement strongest at convex edges (from the bmesh's local
    convexity), like knocks on forged iron or stone."""
    o.data.update()
    P = verts(o)
    Nn = normals(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    cvx = np.zeros(len(P))
    for v in bm.verts:
        if not v.link_edges:
            continue
        acc = 0.0
        for e in v.link_edges:
            w = e.other_vert(v)
            acc += (Vector(P[v.index]) - Vector(P[w.index])).normalized().dot(v.normal)
        cvx[v.index] = max(acc / len(v.link_edges), 0.0)
    bm.free()
    out = np.empty(len(P))
    for i, p in enumerate(P):
        q = Vector(p) * scale + Vector((seed, seed * 0.7, 0))
        n1 = noise.noise(q)
        out[i] = max(n1 - 0.15, 0.0) * (0.35 + 2.5 * cvx[i]) + 0.25 * noise.noise(q * 3.0)
    set_verts(o, P - Nn * (amt * out)[:, None])


def displace(o, fn):
    """o's vertices moved along their normals by fn(P, N) -> metres (numpy, per vertex)."""
    o.data.update()
    P = verts(o)
    Nn = normals(o)
    set_verts(o, P + Nn * fn(P, Nn)[:, None])


def subdivide(o, levels=1, simple=False):
    sb = o.modifiers.new("subd", "SUBSURF")
    sb.levels = sb.render_levels = levels
    if simple:
        sb.subdivision_type = "SIMPLE"
    K._apply_mod(o, sb)


# --------------------------------------------------------------------------------------------------- the rig's extras
def add_bones(bones):
    """Extra bones after the profile's: [(name, parent, head, tail)], in the armature's rest (metres)."""
    arm = bpy.data.objects["UmbralHumanoid"]
    bpy.context.view_layer.objects.active = arm
    for x in bpy.context.selected_objects:
        x.select_set(False)
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    for name, parent, h, t in bones:
        b = eb.get(name) or eb.new(name)
        b.head = Vector(h)
        b.tail = Vector(t)
        b.parent = eb[parent]
        b.use_connect = False
        b.use_deform = True
    bpy.ops.object.mode_set(mode="OBJECT")


def chain(name, parent, top, bottom, segs):
    """A Cloth_ chain from `top` to `bottom` in `segs` bones: [(Cloth_<name>_<i>, parent, head, tail)]."""
    out = []
    top, bottom = Vector(top), Vector(bottom)
    for i in range(segs):
        a = top.lerp(bottom, i / segs)
        b = top.lerp(bottom, (i + 1) / segs)
        out.append(("Cloth_%s_%d" % (name, i), parent if i == 0 else "Cloth_%s_%d" % (name, i - 1), a, b))
    return out


def weight_chains(o, chains, root_bone, root_band=0.12, k_near=2, falloff=None):
    """Skin `o` to cloth chains: each vertex to its two nearest chains (by distance to their segments), along the chain by
    position, blended into `root_bone` over the top `root_band` metres of each chain. chains: [[bone names top..bottom]].
    Replaces o's vertex groups; parent + armature modifier set."""
    arm = bpy.data.objects["UmbralHumanoid"]
    for m in list(o.modifiers):
        if m.type in ("ARMATURE", "DATA_TRANSFER"):
            o.modifiers.remove(m)
    o.vertex_groups.clear()
    P = verts(o)
    Mw = np.array(o.matrix_world)
    Pw = P @ Mw[:3, :3].T + Mw[:3, 3]
    segs = []        # (bone, head, tail, chain index, k)
    for ci, ch in enumerate(chains):
        for k, bn in enumerate(ch):
            b = arm.data.bones[bn]
            segs.append((bn, np.array(b.head_local), np.array(b.tail_local), ci, k))
    nch = len(chains)
    W = {}
    cd = np.full((len(Pw), nch), 1e9)
    for bn, h, t, ci, k in segs:
        d, _ = seg(Pw, h, t)
        cd[:, ci] = np.minimum(cd[:, ci], d)
    order = np.argsort(cd, axis=1)[:, :k_near]
    for vi in range(len(Pw)):
        ds = cd[vi, order[vi]]
        ws = 1.0 / np.maximum(ds, 0.01) ** 2
        ws /= ws.sum()
        for wci, ci in enumerate(order[vi]):
            ch = chains[ci]
            # along the chain: the two segments the vertex lies between
            best, bt = 0, 0.0
            bd = 1e9
            for k, bn in enumerate(ch):
                b = arm.data.bones[bn]
                d, t = seg(Pw[vi:vi + 1], np.array(b.head_local), np.array(b.tail_local))
                if d[0] < bd:
                    bd, best, bt = d[0], k, t[0]
            top = np.array(arm.data.bones[ch[0]].head_local)
            down = np.linalg.norm(Pw[vi] - top)
            rootw = 1.0 - min(max(down / max(root_band, 1e-4), 0.0), 1.0)
            rootw = rootw * rootw * (3 - 2 * rootw)
            wa = ws[wci] * (1.0 - rootw)
            # split between this segment and the next by t (smooth bend)
            if bt > 0.5 and best + 1 < len(ch):
                f = (bt - 0.5)
                W.setdefault(ch[best], np.zeros(len(Pw)))[vi] += wa * (1 - f)
                W.setdefault(ch[best + 1], np.zeros(len(Pw)))[vi] += wa * f
            elif bt < 0.5 and best > 0:
                f = (0.5 - bt)
                W.setdefault(ch[best], np.zeros(len(Pw)))[vi] += wa * (1 - f)
                W.setdefault(ch[best - 1], np.zeros(len(Pw)))[vi] += wa * f
            else:
                W.setdefault(ch[best], np.zeros(len(Pw)))[vi] += wa
            rb = root_bone(Pw[vi]) if callable(root_bone) else root_bone
            W.setdefault(rb, np.zeros(len(Pw)))[vi] += ws[wci] * rootw
    for bn, w in W.items():
        gp = o.vertex_groups.new(name=bn)
        for vi in np.nonzero(w > 1e-4)[0]:
            gp.add([int(vi)], float(w[vi]), "REPLACE")
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm
    o.parent = arm


def mix_weights(o, other_groups, f):
    """Blend o's current weights toward a second weighting (a dict bone -> per-vertex array) by f (per-vertex 0..1)."""
    n = len(o.data.vertices)
    cur = {}
    for gp in o.vertex_groups:
        cur[gp.name] = np.zeros(n)
    for v in o.data.vertices:
        for gr in v.groups:
            cur[o.vertex_groups[gr.group].name][v.index] = gr.weight
    names = set(cur) | set(other_groups)
    out = {}
    for nm in names:
        a = cur.get(nm, np.zeros(n))
        b = other_groups.get(nm, np.zeros(n))
        out[nm] = a * (1 - f) + b * f
    o.vertex_groups.clear()
    for nm, w in out.items():
        gp = o.vertex_groups.new(name=nm)
        for vi in np.nonzero(w > 1e-4)[0]:
            gp.add([int(vi)], float(w[vi]), "REPLACE")


def weights_of(o):
    n = len(o.data.vertices)
    cur = {}
    for gp in o.vertex_groups:
        cur[gp.name] = np.zeros(n)
    for v in o.data.vertices:
        for gr in v.groups:
            cur[o.vertex_groups[gr.group].name][v.index] = gr.weight
    return cur


def rigid(o, bone):
    """o rides one bone whole (props, plates, candles)."""
    arm = bpy.data.objects["UmbralHumanoid"]
    for m in list(o.modifiers):
        if m.type == "ARMATURE":
            o.modifiers.remove(m)
    o.vertex_groups.clear()
    gp = o.vertex_groups.new(name=bone)
    gp.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm
    o.parent = arm


def transfer(o, src, keep=None):
    """o's weights from the nearest surface of `src` (a skinned body), as live_kit.bind does for cloth."""
    arm = bpy.data.objects["UmbralHumanoid"]
    for m in list(o.modifiers):
        if m.type in ("ARMATURE", "DATA_TRANSFER"):
            o.modifiers.remove(m)
    o.vertex_groups.clear()
    for gp in src.vertex_groups:
        o.vertex_groups.new(name=gp.name)
    dt = o.modifiers.new("wt", "DATA_TRANSFER")
    dt.object = src
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    dt.layers_vgroup_select_src = "ALL"
    dt.layers_vgroup_select_dst = "NAME"
    K._apply_mod(o, dt)
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm
    o.parent = arm


def normalize_weights(o, limit=4):
    for x in bpy.context.selected_objects:
        x.select_set(False)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=limit)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)


# ------------------------------------------------------------------------------------------------------- game meshes
def orient_outward(o, tol=0.05):
    """Every island of `o` wound outward (25 Nov: 161 of the Anchoress's 223 gear islands were wound inward, from the
    bmesh builders, so Godot culled their outsides and drew their insides, and the AO bake, its rays sent along the
    inward normal, came out ~0 over the whole gear atlas). An island whose signed volume about its own centre is below
    -tol x (area x rms radius) is reversed; a flat sheet (a ribbon, a banner) is left as it is. Loop data (UVs) follow
    their vertices. Returns the number of faces reversed."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    seen = np.zeros(len(bm.faces), bool)
    flip = []
    for f0 in bm.faces:
        if seen[f0.index]:
            continue
        isl, stack = [], [f0]
        seen[f0.index] = True
        while stack:
            f = stack.pop()
            isl.append(f)
            for v in f.verts:
                for g in v.link_faces:
                    if not seen[g.index]:
                        seen[g.index] = True
                        stack.append(g)
        cs = np.array([f.calc_center_median() for f in isl])
        ns = np.array([f.normal for f in isl])
        ar = np.array([f.calc_area() for f in isl])
        tot = ar.sum()
        if tot < 1e-12:
            continue
        cen = (cs * ar[:, None]).sum(0) / tot
        d = cs - cen
        vol = (ar * (ns * d).sum(1)).sum() / 3.0
        rms = math.sqrt(max((ar * (d * d).sum(1)).sum() / tot, 1e-12))
        if vol < -tol * tot * rms:
            flip.extend(isl)
    if flip:
        bmesh.ops.reverse_faces(bm, faces=flip, flip_multires=True)
        bm.normal_update()
        bm.to_mesh(o.data)
        o.data.update()
    bm.free()
    return len(flip)


def cull_hidden(g_body, covers, reach=0.09, keep=None):
    """Delete the game body's faces every vertex of which sits under a cover (a ray along its normal meets a cover's
    surface within `reach`): flesh under a robe is never seen and only pokes through in motion. keep(P) -> bool mask."""
    deps = bpy.context.evaluated_depsgraph_get()
    trees = []
    for c in covers:
        ce = c.evaluated_get(deps)
        me = ce.to_mesh()
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.transform(c.matrix_world)
        trees.append(BVHTree.FromBMesh(bm))
        bm.free()
        ce.to_mesh_clear()
    me = g_body.data
    me.update()
    hid = np.zeros(len(me.vertices), bool)
    Mw = g_body.matrix_world
    for v in me.vertices:
        p = Mw @ v.co
        n = (Mw.to_3x3() @ v.normal).normalized()
        hit = False
        for t in trees:
            loc, _, _, d = t.ray_cast(p + n * 0.002, n, reach)
            if loc is not None:
                hit = True
                break
        hid[v.index] = hit
    if keep is not None:
        P = verts(g_body)
        hid &= ~keep(P)
    bm = bmesh.new()
    bm.from_mesh(me)
    kill = [f for f in bm.faces if all(hid[v.index] for v in f.verts)]
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    print("AAA_BOSS culled", len(kill), "hidden body faces")


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


# ---------------------------------------------------------------------------------------------------------- bakes
def _emit_route(mats, tag):
    """Every material's BK_<tag> output wired into an emission shader on the output (returns the undo list)."""
    undo = []
    for m in mats:
        nt = m.node_tree
        src = nt.nodes.get("BK_" + tag)
        out = nt.nodes.get("BK_OUT")
        if out is None:
            continue
        em = nt.nodes.new("ShaderNodeEmission")
        em.name = "BK_ROUTE"
        em.inputs["Strength"].default_value = 1.0
        if src is None:
            em.inputs["Color"].default_value = (0, 0, 0, 1)
        else:
            sock = src.outputs[2] if src.type == "MIX" else src.outputs[0]
            nt.links.new(sock, em.inputs["Color"])
        old = [l.from_socket for l in out.inputs[0].links]
        nt.links.new(em.outputs[0], out.inputs[0])
        undo.append((m, em, old))
    return undo


def _emit_unroute(undo):
    for m, em, old in undo:
        nt = m.node_tree
        out = nt.nodes["BK_OUT"]
        nt.nodes.remove(em)
        for s in old:
            nt.links.new(s, out.inputs[0])


def bake(out_dir, stem, pairs, size, cage=0.012, ray=0.05, ao_samples=24, passes=("normal", "albedo", "ao", "rough",
                                                                                         "metal", "emit"), resume=False,
         final=True):
    """(resume: add to the pass images already on disk, a later batch of parts; final: pack the ORM and clean up.)
    Selected-to-active CPU bakes of (source high, target G_) pairs into one atlas a pass, then ORM and emission:
    <out_dir>/<stem>_{albedo,normal,orm,emit}.png (ao/rough/metal intermediates are removed)."""
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.use_denoising = False
    scn.render.bake.margin = 12
    os.makedirs(out_dir, exist_ok=True)
    srcs = [bpy.data.objects[s] for s, _ in pairs]
    mats = {sl.material for o in srcs for sl in o.material_slots if sl.material}
    # rays see only the high sources (their own and each other's occlusion): the game copies and the low body sit on top of
    # them and would shade every AO ray at once
    hidden = []
    for o in bpy.data.objects:
        if o.type == "MESH" and o not in srcs and o.visible_diffuse:
            hidden.append(o)
            o.visible_diffuse = o.visible_glossy = o.visible_shadow = o.visible_transmission = False
    for s, t in pairs:
        for nm in (s, t):
            o = bpy.data.objects[nm]
            o.hide_set(False)
            o.hide_render = False
    kinds = {"normal": (dict(type="NORMAL", normal_space="TANGENT"), 1, True, None),
             "albedo": (dict(type="EMIT"), 1, False, "COL"),
             "ao": (dict(type="AO"), ao_samples, True, None),
             "rough": (dict(type="EMIT"), 1, True, "ROUGH"),
             "metal": (dict(type="EMIT"), 1, True, "METAL"),
             "emit": (dict(type="EMIT"), 1, False, "EMIT")}
    for pas in passes:
        kw, samples, data, route = kinds[pas]
        im = bpy.data.images.get("BK_" + stem + "_" + pas)
        if im:
            bpy.data.images.remove(im)
        path = os.path.join(out_dir, "%s_%s.png" % (stem, pas))
        if resume and os.path.exists(path):
            im = bpy.data.images.load(path, check_existing=False)
            im.name = "BK_" + stem + "_" + pas
            if data:
                im.colorspace_settings.name = "Non-Color"
            im.pixels[0]                                    # (the buffer loaded before the bake writes into it)
        else:
            im = bpy.data.images.new("BK_" + stem + "_" + pas, size, size, alpha=False, is_data=data, float_buffer=(pas == "normal"))
        tm = K._bake_target("BKM_" + stem + "_" + pas, im)
        scn.cycles.samples = samples
        undo = _emit_route(mats, route) if route else []
        for i, (src, tgt) in enumerate(pairs):
            go = bpy.data.objects[tgt]
            go.data.materials.clear()
            go.data.materials.append(tm)
            for x in bpy.context.selected_objects:
                x.select_set(False)
            bpy.data.objects[src].select_set(True)
            go.select_set(True)
            bpy.context.view_layer.objects.active = go
            bpy.ops.object.bake(use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=ray, margin=12,
                                use_clear=(i == 0 and not resume), **kw)
        _emit_unroute(undo)
        im.filepath_raw = os.path.join(out_dir, "%s_%s.png" % (stem, pas))
        im.file_format = "PNG"
        im.save()
        bpy.data.images.remove(im)
        print("AAA_BOSS baked", stem, pas)
    for o in hidden:
        o.visible_diffuse = o.visible_glossy = o.visible_shadow = o.visible_transmission = True
    if not final:
        return
    ao = K._px(os.path.join(out_dir, stem + "_ao.png"))
    ro = K._px(os.path.join(out_dir, stem + "_rough.png"))
    mt = K._px(os.path.join(out_dir, stem + "_metal.png"))
    o = np.zeros_like(ao)
    o[0::4] = ao[0::4]
    o[1::4] = ro[0::4]
    o[2::4] = mt[0::4]
    o[3::4] = 1.0
    im = bpy.data.images.new("BK_" + stem + "_orm", size, size, alpha=False, is_data=True)
    im.pixels.foreach_set(o)
    im.filepath_raw = os.path.join(out_dir, stem + "_orm.png")
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)
    for p in ("ao", "rough", "metal"):
        os.remove(os.path.join(out_dir, "%s_%s.png" % (stem, p)))


def _drop_icc(path):
    """Blender 5 writes an ICC profile (APP2) into a colour picture's JPEG and Godot 4.7 refuses to load such a file
    ("Error loading image", 9 Dec: the albedo and emission, not the ORM): the segment is cut out, the picture untouched."""
    b = open(path, "rb").read()
    i, out = 2, [b[:2]]
    while i + 4 <= len(b) and b[i] == 0xFF and b[i + 1] != 0xDA:
        n = int.from_bytes(b[i + 2:i + 4], "big")
        if not (b[i + 1] == 0xE2 and b[i + 4:i + 15] == b"ICC_PROFILE"):
            out.append(b[i:i + 2 + n])
        i += 2 + n
    out.append(b[i:])
    open(path, "wb").write(b"".join(out))


def _box(x, r):
    """Mean over a (2r+1)^2 window, edges repeated (x: h, w, c)."""
    k = 2 * r + 1
    for ax in (0, 1):
        pad = [(0, 0)] * 3
        pad[ax] = (r + 1, r)
        c = np.cumsum(np.pad(x, pad, mode="edge"), axis=ax, dtype=np.float64)
        x = ((np.take(c, range(k, c.shape[ax]), axis=ax) - np.take(c, range(0, c.shape[ax] - k), axis=ax)) / k).astype(np.float32)
    return x


def soften_normal(px, r, keep):
    """A normal picture (h, w, 4, 0..1) whose part finer than a (2r+1)^2 box keeps `keep` of itself, renormalised: a weave
    baked at 2-3 texels a thread sparkles at screen resolution under TAA (the Ascended Warden's robe, 9 Dec)."""
    xy = px[..., :2] * 2.0 - 1.0
    lo = _box(xy, r)
    xy = lo + keep * (xy - lo)
    xy = xy / np.maximum(np.sqrt((xy ** 2).sum(-1)), 1.0)[..., None]       # (never longer than the unit)
    px[..., :2] = xy * 0.5 + 0.5
    px[..., 2] = np.sqrt(np.maximum(1.0 - (xy ** 2).sum(-1), 0.0)) * 0.5 + 0.5
    return px


def finish_textures(out_dir, stem, size_out=None, jpg=True, soften=None):
    """The game copies: albedo/ORM/emission as JPEG (quality 92; the importer recompresses to VRAM anyway), the normal a
    PNG (8-bit), optionally downsized. The bake PNGs are replaced. `soften`: (r, keep) for soften_normal on the normal
    (a spec's SOFTEN[set])."""
    for pas, fmt in (("albedo", "JPEG" if jpg else "PNG"), ("orm", "JPEG" if jpg else "PNG"), ("emit", "JPEG" if jpg else "PNG"),
                     ("normal", "PNG")):
        src = os.path.join(out_dir, "%s_%s.png" % (stem, pas))
        if not os.path.exists(src):
            continue
        im = bpy.data.images.load(src, check_existing=False)
        if pas != "albedo" and pas != "emit":
            im.colorspace_settings.name = "Non-Color"
        w, h = im.size
        px = np.empty(w * h * 4, np.float32)
        im.pixels.foreach_get(px)                      # (loads the buffer: a FILE image re-pointed elsewhere has none)
        bpy.data.images.remove(im)
        if pas == "normal" and stem.endswith("_body"):  # a ray that missed the high leaves a wild normal (9 Dec: chrome
            p4 = px.reshape(-1, 4)                      # sparkle in the Abbot's sunk orbits): skin tilted past 60 degrees is flat
            p4[p4[:, 2] < 0.75, :3] = (0.5, 0.5, 1.0)
        if pas == "normal" and soften:
            px = soften_normal(px.reshape(h, w, 4), *soften).ravel()
        if size_out and w != size_out:
            w = h = size_out
        im_w = w
        im = bpy.data.images.new("FT_" + stem + "_" + pas, w, h, alpha=False,
                                 is_data=(pas not in ("albedo", "emit")))
        if size_out and len(px) != im_w * h * 4:
            tmp = bpy.data.images.new("FT_tmp", int(np.sqrt(len(px) // 4)), int(np.sqrt(len(px) // 4)), alpha=False)
            tmp.pixels.foreach_set(px)
            tmp.scale(w, h)
            px = np.empty(w * h * 4, np.float32)
            tmp.pixels.foreach_get(px)
            bpy.data.images.remove(tmp)
        im.pixels.foreach_set(px)
        ext = ".jpg" if fmt == "JPEG" else ".png"
        dst = os.path.join(out_dir, "%s_%s%s" % (stem, pas, ext))
        im.filepath_raw = dst
        im.file_format = fmt
        if fmt == "JPEG":
            bpy.context.scene.render.image_settings.quality = 92
            im.save(quality=92)
            _drop_icc(dst)
        else:
            im.save()
        bpy.data.images.remove(im)
        if dst != src:
            os.remove(src)


def tex_path(out_dir, stem, pas):
    for ext in (".jpg", ".png"):
        p = os.path.join(out_dir, "%s_%s%s" % (stem, pas, ext))
        if os.path.exists(p):
            return p
    return None


def game_material(name, out_dir, stem, double=False):
    """Principled with the baked albedo, normal, ORM (occlusion via the glTF output group, real metallic) and emission."""
    m = bpy.data.materials.get(name)
    if m:
        bpy.data.materials.remove(m)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    b = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(b.outputs[0], out.inputs[0])
    alb = nt.nodes.new("ShaderNodeTexImage")
    alb.image = K._load(tex_path(out_dir, stem, "albedo"), False)
    nt.links.new(alb.outputs["Color"], b.inputs["Base Color"])
    nrm = nt.nodes.new("ShaderNodeTexImage")
    nrm.image = K._load(tex_path(out_dir, stem, "normal"), True)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    om = nt.nodes.new("ShaderNodeTexImage")
    om.image = K._load(tex_path(out_dir, stem, "orm"), True)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(om.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    gg = bpy.data.node_groups.get("glTF Material Output")
    if gg is None:
        gg = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        gg.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gn = nt.nodes.new("ShaderNodeGroup")
    gn.node_tree = gg
    nt.links.new(sep.outputs["Red"], gn.inputs["Occlusion"])
    ep = tex_path(out_dir, stem, "emit")
    if ep:
        em = nt.nodes.new("ShaderNodeTexImage")
        em.image = K._load(ep, False)
        nt.links.new(em.outputs["Color"], b.inputs["Emission Color"])
        b.inputs["Emission Strength"].default_value = 1.0
    m.use_backface_culling = not double
    return m


def export(path, parts, anims=True):
    """The armature + G_<parts>, skinned, textures embedded, every NLA track a clip (sampled each frame at 30 fps)."""
    arm = bpy.data.objects["UmbralHumanoid"] if "UmbralHumanoid" in bpy.data.objects else None
    rigs = [o for o in bpy.data.objects if o.type == "ARMATURE" and o.get("aaa_rig")] or ([arm] if arm else [])
    arm = rigs[0]
    for b in arm.pose.bones:
        b.rotation_mode = "QUATERNION"
        b.rotation_quaternion = (1, 0, 0, 0)
        b.location = (0, 0, 0)
    if arm.animation_data:
        arm.animation_data.action = None
    scn = bpy.context.scene
    scn.render.fps = 30
    scn.render.fps_base = 1.0
    objs = [arm] + [bpy.data.objects["G_" + p] for p in parts]
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.hide_viewport = False
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
    kw = dict(filepath=path, export_format="GLB", use_selection=True, export_skins=True, export_morph=False,
              export_apply=False, export_yup=True, export_tangents=True, export_animations=anims)
    if anims:
        # (slide to zero: the actions are keyed from frame 1, and without it every clip began 1/30 s late in Godot, a loop
        # holding its first pose a frame at each seam)
        kw.update(export_animation_mode="NLA_TRACKS", export_force_sampling=True, export_frame_step=1, export_anim_slide_to_zero=True,
                  export_optimize_animation_size=False, export_def_bones=False)
    bpy.ops.export_scene.gltf(**kw)
    print("AAA_BOSS exported", path, os.path.getsize(path) // 1024, "KB")


# --------------------------------------------------------------------------------------------------------- review
def night_rig(key=1.6, rim=2.2, fill=0.18, rim_col=(1.0, 0.55, 0.25), key_col=(0.55, 0.68, 1.0), ground=True):
    """The review light: a cold moon key, a warm fire rim from behind, a faint blue fill, a dark ground (CPU Cycles)."""
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.samples = 64
    scn.cycles.use_denoising = True
    scn.view_settings.view_transform = "AgX"
    scn.view_settings.look = "AgX - Medium High Contrast"
    w = scn.world or bpy.data.worlds.new("World")
    scn.world = w
    w.use_nodes = True
    bg = next(nd for nd in w.node_tree.nodes if nd.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.010, 0.013, 0.026, 1)
    bg.inputs[1].default_value = 1.0
    for nm, rot, col, en in (("RV_Moon", (0.85, 0.1, -0.7), key_col, key), ("RV_Rim", (1.35, 0.0, 2.6), rim_col, rim),
                              ("RV_Fill", (1.2, 0, 0.9), (0.4, 0.45, 0.8), fill)):
        L = bpy.data.objects.get(nm)
        if not L:
            L = bpy.data.objects.new(nm, bpy.data.lights.new(nm, "SUN"))
            scn.collection.objects.link(L)
        L.rotation_euler = rot
        L.data.color = col
        L.data.energy = en
        L.data.angle = 0.05
    if ground and not bpy.data.objects.get("RV_Ground"):
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=12)
        gobj = obj("RV_Ground", bm)
        gm = bpy.data.materials.new("RV_GroundMat")
        gm.use_nodes = True
        bsdf = next(n for n in gm.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = (0.02, 0.022, 0.03, 1)
        bsdf.inputs["Roughness"].default_value = 0.9
        gobj.data.materials.append(gm)


def render_views(objs, out_png, views, res=(640, 900), lens=55, pad=1.15, target=None, size=None, samples=64):
    """Renders each view ((dir x, y, z) toward the camera, or (dir, look_at, dist)) into one strip (side by side)."""
    scn = bpy.context.scene
    scn.cycles.samples = samples
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    ctr = target if target is not None else (lo + hi) / 2
    ext = size if size is not None else max((hi - lo).length * 0.5, 0.3)
    cam = bpy.data.objects.get("RV_Cam") or bpy.data.objects.new("RV_Cam", bpy.data.cameras.new("RV_Cam"))
    if cam.name not in scn.collection.objects:
        scn.collection.objects.link(cam)
    scn.camera = cam
    cam.data.lens = lens
    cam.data.sensor_fit = "VERTICAL"
    scn.render.resolution_x, scn.render.resolution_y = res
    scn.render.resolution_percentage = 100
    fov = 2 * math.atan(cam.data.sensor_height / 2 / lens)
    tiles = []
    for i, v in enumerate(views):
        if len(v) == 3 and isinstance(v[0], (int, float)):
            d, at, dist = Vector(v).normalized(), ctr, ext * pad / math.tan(fov / 2)
        else:
            d, at, dist = Vector(v[0]).normalized(), Vector(v[1]), v[2]
        cam.location = at + d * dist
        cam.rotation_euler = (at - cam.location).to_track_quat("-Z", "Y").to_euler()
        p = out_png.replace(".png", "_%d.png" % i)
        scn.render.filepath = p
        bpy.ops.render.render(write_still=True)
        tiles.append(p)
    ims = [K._px(p).reshape(res[1], res[0], 4) for p in tiles]
    strip = np.concatenate(ims, axis=1)
    im = bpy.data.images.new("RV_strip", strip.shape[1], strip.shape[0], alpha=False)
    im.pixels.foreach_set(strip.ravel())
    im.filepath_raw = out_png
    im.file_format = "PNG"
    im.save()
    bpy.data.images.remove(im)
    for p in tiles:
        os.remove(p)
    return out_png


# ------------------------------------------------------------------------------------------------- garments (shared)
def body_region(P, name, keep):
    """A copy of <P>_Body keeping the faces whose centre passes keep(c): the start of a fitted garment."""
    src = bpy.data.objects[P + "_Body"]
    o = src.copy()
    o.data = src.data.copy()
    o.name = o.data.name = name
    bpy.context.scene.collection.objects.link(o)
    for m in list(o.modifiers):
        o.modifiers.remove(m)
    o.vertex_groups.clear()
    o.data.materials.clear()
    while o.data.uv_layers:
        o.data.uv_layers.remove(o.data.uv_layers[0])
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(o.data)
    bm.free()
    return o


def bell_sleeve(P, name, side, colliders, r0=0.068, flare=0.12, extra=0.1, rings=22, segs=36, seed=3.0):
    """A sleeve from the elbow flaring past the wrist, pinned round the forearm, draped, torn at the cuff."""
    J = K.joints_v(P)
    sd = "l" if side == "L" else "r"
    el, wr = J[sd + "-elbow"], J[sd + "-hand"]
    d = (wr - el).normalized()
    ln = (wr - el).length + extra
    side_v = d.cross(Vector((0, 0, 1))).normalized()
    up_v = side_v.cross(d).normalized()
    bm = bmesh.new()
    R = []
    for i in range(rings):
        t = i / (rings - 1)
        r = r0 + flare * t ** 1.5
        ctr = el + d * (ln * t)
        R.append([bm.verts.new(ctr + (side_v * math.cos(2 * math.pi * k / segs) + up_v * math.sin(2 * math.pi * k / segs)) * r)
                  for k in range(segs)])
    for i in range(rings - 1):
        for k in range(segs):
            bm.faces.new((R[i][k], R[i][(k + 1) % segs], R[i + 1][(k + 1) % segs], R[i + 1][k]))
    sl = obj(name, bm, smooth=False)
    drape(sl, range(segs * 2), frames=70, mass=0.3, tension=10, bending=0.15, air=3.0, quality=10, colliders=colliders)
    tear(sl, hem_axis=tuple(-d), depth=0.05, tatter=0.3, holes=0.3, seed=seed, keep_top=0.1)
    return sl


def mantle(P, name, colliders, R1=1.2, a_deg=122, drop=0.3, nr=34, na=96, r0=0.12, lift=0.03, frames=150):
    """A cope/shawl/cloak: a sector of cloth round the neck (0 = the back), pinned at the collar, draped on colliders."""
    J = K.joints_v(P)
    neck = J["neck"]
    C = Vector((0.0, neck.y + 0.01, neck.z + lift))
    bm = bmesh.new()
    a0, a1 = math.radians(-a_deg), math.radians(a_deg)
    G = []
    for i in range(nr):
        t = i / (nr - 1)
        r = r0 + (R1 - r0) * t
        G.append([bm.verts.new(C + Vector((math.sin(a0 + (a1 - a0) * k / (na - 1)) * r,
                                            math.cos(a0 + (a1 - a0) * k / (na - 1)) * r * 0.86, -(r - r0) * drop)))
                  for k in range(na)])
    for i in range(nr - 1):
        for k in range(na - 1):
            bm.faces.new((G[i][k], G[i][k + 1], G[i + 1][k + 1], G[i + 1][k]))
    o = obj(name, bm, smooth=False)
    drape(o, range(na * 3), frames=frames, mass=0.35, tension=40, bending=0.35, self_col=True, air=2.5, quality=12,
          colliders=colliders)
    return o


def hood(P, name, colliders, opening=58.0, peak=(0.0, 0.06, 0.09), brim=0.03, depth_v=140.0, collar=0.9, size=1.0):
    """A deep hood with a collar that falls onto the shoulders (started standing out, so it begins inside nothing)."""
    J = K.joints_v(P)
    hc = (J["head"] + J["head-2"]) * 0.5 + Vector((0, 0.012, 0.0))
    rh = ((J["head-2"] - J["head"]).length * 0.55 + 0.035) * size
    bm = bmesh.new()
    nv, nu = 30, 60
    G = []
    for i in range(nv):
        v = i / (nv - 1)
        phi = math.radians(8 + depth_v * v)
        row = []
        for k in range(nu):
            u = k / (nu - 1)
            gap = 0.0
            if 0.3 < v < 0.86:
                gap = math.radians(opening) * math.sin(math.pi * (v - 0.3) / 0.56) ** 0.7
            a = (-math.pi + gap) + (2 * math.pi - 2 * gap) * u
            r = rh * (1.0 + 0.12 * v)
            # below the chin the collar does not follow the sphere down into the body: it stands out level and only a little
            # lower, a ruff that the sim lets fall onto the shoulders
            down = max(0.0, phi - math.radians(105))
            ph = min(phi, math.radians(105))
            p = hc + Vector((math.sin(a) * math.sin(ph) * r, math.cos(a) * math.sin(ph) * r * 1.08, math.cos(ph) * r * 1.05))
            if down > 0:
                k = down / max(math.radians(8 + depth_v) - math.radians(105), 1e-3)
                p += Vector((math.sin(a), math.cos(a) * 1.08, 0)) * (0.3 * collar * k) - Vector((0, 0, 0.07 * k))
            pk = math.exp(-((phi - math.radians(30)) / 0.42) ** 2) * math.exp(-(a / 0.9) ** 2)
            p += Vector(peak) * pk
            br = math.exp(-((v - 0.3) / 0.1) ** 2) * (1 - math.cos(a)) * 0.5
            p += Vector((0, -brim, brim * 0.3)) * br
            row.append(bm.verts.new(p))
        G.append(row)
    for i in range(nv - 1):
        for k in range(nu - 1):
            bm.faces.new((G[i][k], G[i][k + 1], G[i + 1][k + 1], G[i + 1][k]))
    o = obj(name, bm, smooth=False)
    b2 = bmesh.new()
    b2.from_mesh(o.data)
    bmesh.ops.remove_doubles(b2, verts=b2.verts, dist=0.003)
    b2.to_mesh(o.data)
    b2.free()
    drape(o, [v.index for v in o.data.vertices if v.co.z > hc.z + rh * 0.35], frames=60, mass=0.35, tension=16, bending=0.6,
          air=3.0, quality=10, colliders=colliders)
    return o


def sim_copy(o, name, thick=0.008):
    """A plain copy of a draped garment to collide the next one against (modifiers dropped, not rendered)."""
    c = o.copy()
    c.data = o.data.copy()
    c.name = name
    bpy.context.scene.collection.objects.link(c)
    for m in list(c.modifiers):
        c.modifiers.remove(m)
    c["col_thick"] = thick
    c.hide_render = True
    return c


def pack_uv(objs, margin=0.004):
    """Repack the objects' existing UV islands into 0..1 (MakeHuman's own islands kept, the culled body's visible ones
    scaled up to fill the atlas)."""
    for x in bpy.context.selected_objects:
        x.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()          # an island's UV area follows its real area: even texel density
    bpy.ops.uv.pack_islands(margin=margin, rotate=True, shape_method="CONCAVE")
    bpy.ops.object.mode_set(mode="OBJECT")
    for o in objs:
        uv = o.data.uv_layers.active.data
        us = [d.uv for d in uv]
        print("AAA_BOSS uv %s: %.3f..%.3f, %.3f..%.3f" % (o.name, min(u.x for u in us), max(u.x for u in us),
                                                        min(u.y for u in us), max(u.y for u in us)))


def unwrap(o, angle=1.15, keep=True):
    """A part's own UVs (smart projection of its clean mesh, in metres: islands keep their real size, so texel density is
    even when they are packed together). A part that already has UVs from its build keeps them (keep)."""
    if keep and o.data.uv_layers and o.get("uv_built"):
        return
    if not o.data.polygons:
        raise RuntimeError("%s has no faces to unwrap (a build step deleted it all)" % o.name)
    if not o.data.uv_layers:
        o.data.uv_layers.new(name="UVMap")
    for x in bpy.context.selected_objects:
        x.select_set(False)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=angle, island_margin=0.002, area_weight=0.0, scale_to_bounds=False,
                             correct_aspect=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def body_shape(g, P, starve, extra=None):
    """The game body given the high's broad shapes (the starved anatomy and the character's own: a skull's sunken orbits
    and nose, ribs): its silhouette matches the sculpt, and the bake's rays meet the high instead of missing a face sunk
    5 cm behind them (the Abbot's face baked black). The fine skin passes stay in the bake only."""
    if g.get("shaped"):
        return
    import importlib
    W = importlib.import_module("aaa_wretch_live")
    J = K.joints(P)
    g.data.update()
    Pv = verts(g)
    Nn = normals(g)
    D = W.anatomy(Pv, J) * starve
    if extra:
        D = D + extra(Pv, Nn, J)
    set_verts(g, Pv + Nn * D[:, None])
    g["shaped"] = 1


def bind_islands(o, bone_of):
    """Each connected piece of `o` rides ONE bone, chosen by bone_of(centroid): a candle never splits between the chest and
    a shoulder (split per vertex, it stretched ten times its length when the shoulder moved)."""
    arm = next(a for a in bpy.data.objects if a.type == "ARMATURE")
    for m in list(o.modifiers):
        if m.type == "ARMATURE":
            o.modifiers.remove(m)
    o.vertex_groups.clear()
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    seen = set()
    for v in bm.verts:
        if v.index in seen:
            continue
        isl, stack = [], [v]
        seen.add(v.index)
        while stack:
            x = stack.pop()
            isl.append(x.index)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    stack.append(y)
        c = sum((o.matrix_world @ bm.verts[i].co for i in isl), Vector()) / len(isl)
        bn = bone_of(c)
        gp = o.vertex_groups.get(bn) or o.vertex_groups.new(name=bn)
        gp.add(isl, 1.0, "REPLACE")
    bm.free()
    am = o.modifiers.new("rig", "ARMATURE")
    am.object = arm
    o.parent = arm


def remap_groups(o, mapping):
    """Move weights from one bone to another (a hood's collar off the upper arms onto the shoulders)."""
    w = weights_of(o)
    for src, dst in mapping.items():
        if src in w:
            w[dst] = w.get(dst, 0.0) + w.pop(src)
    o.vertex_groups.clear()
    for nm, arr in w.items():
        gp = o.vertex_groups.new(name=nm)
        for vi in np.nonzero(arr > 1e-4)[0]:
            gp.add([int(vi)], float(min(arr[vi], 1.0)), "REPLACE")


def smooth_weights(o, factor=0.5, repeat=4):
    """Relax a garment's weights along its own surface (neighbours that took their weights from different parts of the
    body, the torso and the arm at an armpit, sheared it at the shoulder), then keep four a vertex, normalised."""
    for x in bpy.context.selected_objects:
        x.select_set(False)
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="WEIGHT_PAINT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=factor, repeat=repeat)
    bpy.ops.object.mode_set(mode="OBJECT")
    normalize_weights(o)


NECK_TO_CHEST = {"Neck": "UpperChest", "Head": "UpperChest", "Jaw": "UpperChest"}
JAW_TO_HEAD = {"Jaw": "Head", "LeftEye": "Head", "RightEye": "Head"}
ARMS_TO_SHOULDERS = {"LeftUpperArm": "LeftShoulder", "RightUpperArm": "RightShoulder", "LeftLowerArm": "LeftShoulder",
                     "RightLowerArm": "RightShoulder"}
