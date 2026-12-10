"""Shared by the kinds whose hard gear is most of them (spitter, cinder_caster, ossuant, bulwark): touches to what
aaa_foe.py carried over from the old models, called from a kind's gear(arm, objs). Not a kind. (A prop held in a fist on a
Prop_hand_* bone is turned into the fist by aaa_foe.rest_pose, not here.)"""
import sys

import bpy
import numpy as np

B = sys.modules["__main__"]          # aaa_foe.py runs as the script: its posmap and LUM


def named(objs):
    return {o.name.split(".")[0]: o for o in objs}


def albedo(o):
    """The picture node on a carried prop's base colour."""
    b = next(n for n in o.data.materials[0].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    return b.inputs["Base Color"].links[0].from_node


def tint(o, rgb, sat=1.0, mottle=0.0, seed=0.0):
    """A carried prop's own part of its old atlas, recoloured (the old gear was painted for a darker body: beside the
    photographed skin its leather read salmon and its linen clean); `mottle`: stained in blotches, as the cloth is.
    A new picture: a packed one saves as it was."""
    node = albedo(o)
    w, h = node.image.size
    pos, hit = B.posmap(o, w)
    a = np.empty(w * h * 4, np.float32)
    node.image.pixels.foreach_get(a)
    a = a.reshape(h, w, 4)
    px = a[hit][:, :3]
    g = (px @ B.LUM)[:, None]
    px = (g + (px - g) * sat) * np.array(rgb, np.float32)
    if mottle:
        px *= (1.0 - mottle * B.smooth(0.35, 0.7, B.fbm(pos[hit], 9.0, seed)))[:, None]
    a[hit, :3] = px
    node.image = B.image(node.image.name.split(".")[0], a, bpy.app.tempdir)


def parts(o):
    """The prop's loose parts as lists of vertex indices (the glTF split each at its seams and hard edges: vertices at
    one place are one)."""
    key = {}
    root = list(range(len(o.data.vertices)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for v in o.data.vertices:
        k = (round(v.co.x, 4), round(v.co.y, 4), round(v.co.z, 4))
        root[find(v.index)] = find(key.setdefault(k, v.index))
    for e in o.data.edges:
        root[find(e.vertices[0])] = find(e.vertices[1])
    out = {}
    for i in range(len(root)):
        out.setdefault(find(i), []).append(i)
    return list(out.values())


def on_skin(o, body, rigid=False):
    """A carried prop that lies on the skin takes the skin's weights under it. The old rig set its spine's bones higher
    than this one's (and left some vertices on no bone: the importer gave them the hips), so a strap or a rib bound
    there followed the wrong bone at a bend. rigid: each loose part (a plate, a spike) wholly as the skin nearest its
    middle, so it rides the body and does not bend."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    from mathutils.interpolate import poly_3d_calc
    me = body.data
    bvh = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices[:] for p in me.polygons])
    names = {g.index: g.name for g in body.vertex_groups}
    todo = parts(o) if rigid else [[v.index] for v in o.data.vertices]
    mids = [sum((o.data.vertices[i].co for i in part), Vector()) / len(part) for part in todo]
    o.vertex_groups.clear()
    for part, mid in zip(todo, mids):
        loc, _n, i, _d = bvh.find_nearest(mid)
        vs = me.polygons[i].vertices
        tot = {}
        for j, wj in zip(vs, poly_3d_calc([me.vertices[j].co for j in vs], loc)):
            for g in me.vertices[j].groups:
                tot[names[g.group]] = tot.get(names[g.group], 0.0) + wj * g.weight
        for n, w in tot.items():
            if w > 0.02:
                (o.vertex_groups.get(n) or o.vertex_groups.new(name=n)).add(part, w, "REPLACE")


def over(o, unders, gap, pick=None):
    """A plate stands off what is worn under it (the old plate lay on bare skin, a fitted set on the bare body: this
    body wears mail or cloth there). Every vertex `pick` takes (by its place; None: all) that is inside the cloth, or
    nearer to it than `gap`, moves out to `gap`: by the most any vertex round it needs, evened out, along the cloth's
    faces evened out (so a plate keeps its shape and does not take the cloth's folds), then whatever is still under by
    its own."""
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    from mathutils.kdtree import KDTree
    vs, ps = [], []
    for u in unders:
        n = len(vs)
        vs += [v.co.copy() for v in u.data.vertices]
        ps += [[n + i for i in p.vertices] for p in u.data.polygons]
    bvh = BVHTree.FromPolygons(vs, ps)
    mine = [v for v in o.data.vertices if pick is None or pick(v.co)]

    def need(v):
        loc, nrm, _i, d = bvh.find_nearest(v.co)
        h = (v.co - loc).dot(nrm)
        return (gap - h if h < gap and d < 0.08 else 0.0), nrm
    raw = [need(v) for v in mine]
    kd = KDTree(len(mine))
    for i, v in enumerate(mine):
        kd.insert(v.co, i)
    kd.balance()
    near = [[j for _c, j, _d in kd.find_range(v.co, 0.045)] for v in mine]
    most = [max(raw[j][0] for j in ns) for ns in near]
    for v, ns in zip(mine, near):
        way = sum((raw[j][1] for j in ns), Vector())
        if way.length > 1e-6:
            v.co += way.normalized() * (sum(most[j] for j in ns) / len(ns))
    for v in mine:
        m, nrm = need(v)
        v.co += nrm * m


def _picture(o, socket):
    b = next(n for n in o.data.materials[0].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    node = b.inputs[socket].links[0].from_node
    return node if node.type == "TEX_IMAGE" else node.inputs[0].links[0].from_node


def forge(o, seed, iron=(0.21, 0.21, 0.225), rust=(0.24, 0.115, 0.055)):
    """Plate as forged iron, painted in the body's space over the piece's own light and dark: blackened steel, rust in
    blotches (rough, not metal), bright scratches; its occlusion kept, roughness and metal written (a fitted set comes
    out of the cloth painter as cloth; an old plate's atlas was near black)."""
    na, no = _picture(o, "Base Color"), _picture(o, "Roughness")
    w, h = na.image.size
    pos, hit = B.posmap(o, w)
    p = pos[hit]
    a = np.empty(w * h * 4, np.float32)
    na.image.pixels.foreach_get(a)
    a = a.reshape(h, w, 4)
    lum = a[hit][:, :3] @ B.LUM
    lum = np.clip(lum / max(float(np.percentile(lum, 80)), 1e-3), 0.45, 1.2)
    # (the rust's blotches on turned axes: value noise has edges along its own, and one ran straight down a helm's middle)
    q = p @ np.array(((0.36, 0.48, -0.8), (-0.8, 0.6, 0.0), (0.48, 0.64, 0.6)), np.float32)
    r = B.smooth(0.52, 0.72, B.fbm(q, 7.0, seed)) * (0.5 + 0.5 * B.noise3(p, 90.0, seed + 1.0))
    scr = (1.0 - B.smooth(0.0, 0.012, np.abs(B.fbm(p * np.array((1.0, 1.0, 5.0), np.float32), 14.0, seed + 2.0, 3) - 0.5))) \
        * B.smooth(0.45, 0.6, B.fbm(p, 4.0, seed + 3.0)) * (1.0 - r)
    col = np.array(iron, np.float32) * (lum * (0.75 + 0.5 * B.fbm(p, 35.0, seed + 4.0)))[:, None]
    col = col * (1.0 - r[:, None]) + np.array(rust, np.float32) * (r * (0.6 + 0.8 * B.noise3(p, 60.0, seed + 5.0)))[:, None]
    col += 0.09 * scr[:, None]
    a[hit, :3] = col
    na.image = B.image(na.image.name.split(".")[0], a, bpy.app.tempdir)
    m = np.empty((no.image.size[0] * no.image.size[1] * 4), np.float32)
    no.image.pixels.foreach_get(m)
    m = m.reshape(no.image.size[1], no.image.size[0], 4)
    oh = hit if m.shape[0] == h else B.posmap(o, m.shape[0])[1]
    assert oh.sum() == len(p), "the piece's colour and occlusion pictures differ in size"
    m[oh, 1] = 0.5 + 0.16 * (B.fbm(p, 50.0, seed + 6.0) - 0.5) + 0.38 * r - 0.2 * scr
    m[oh, 2] = 0.9 * (1.0 - r)
    no.image = B.image(no.image.name.split(".")[0], m, bpy.app.tempdir, True)
    pad(o)


def pad(o, rounds=48):
    """Every picture of a solid piece bled outward from its painted texels (the old atlas's colours were left round the islands
    and mip levels read them: yellow wedges in a knee disc's fan), its colour's alpha 1 and the material taking none (a piece
    out of the cloth painter tears, and the glb said BLEND for iron). Painted texels are not touched."""
    nt = o.data.materials[0].node_tree
    for lk in list(next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED").inputs["Alpha"].links):
        nt.links.remove(lk)
    for node in [n for n in nt.nodes if n.type == "TEX_IMAGE"]:
        w, h = node.image.size
        hit = B.posmap(o, w)[1]
        a = np.empty(w * h * 4, np.float32)
        node.image.pixels.foreach_get(a)
        a = a.reshape(h, w, 4)
        for _ in range(rounds):
            for ax, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
                take = np.roll(hit, s, ax) & ~hit
                a[take] = np.roll(a, s, ax)[take]
                hit = hit | take
        a[..., 3] = 1.0
        node.image = B.image(node.image.name.split(".")[0], a, bpy.app.tempdir, node.image.colorspace_settings.name == "Non-Color")


def hug(o, body, gap=0.004, reach=0.07, only=None):
    """A strap lies on the skin (the spitter's harness was cut for a shallower back: it stood 1-4 cm off the new one, its
    ribbons faceted and bright at the edge, its shoulder ends up over the trapezius like tabs). Every vertex within `reach`
    of the skin is brought to `gap` above it, as far as the lowest vertex round it needs (a strap keeps its thickness) and
    evened out along the strap. `only`: the indices of the vertices to bring (the rest stay)."""
    from mathutils.bvhtree import BVHTree
    from mathutils.kdtree import KDTree
    me = body.data
    bvh = BVHTree.FromPolygons([v.co for v in me.vertices], [p.vertices[:] for p in me.polygons])
    vs = [o.data.vertices[i] for i in (range(len(o.data.vertices)) if only is None else only)]
    hit = [bvh.find_nearest(v.co) for v in vs]                                  # (place, normal, face, distance)
    h = [(v.co - c[0]).dot(c[1]) for v, c in zip(vs, hit)]
    kd = KDTree(len(vs))
    for i, v in enumerate(vs):
        kd.insert(v.co, i)
    kd.balance()
    thick = [[j for _c, j, _d in kd.find_range(v.co, 0.012)] for v in vs]
    wide = [[j for _c, j, _d in kd.find_range(v.co, 0.03)] for v in vs]
    need = [(gap - min(h[j] for j in ns)) if hit[i][3] < reach else 0.0 for i, ns in enumerate(thick)]
    for i, v in enumerate(vs):
        if hit[i][3] < reach:
            v.co += hit[i][1] * (sum(need[j] for j in wide[i]) / len(wide[i]))


def cut(o, gone):
    """The faces whose every vertex `gone` takes (by its place) are deleted."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(gone(v.co) for v in f.verts)], context="FACES")
    bm.to_mesh(o.data)
    bm.free()
