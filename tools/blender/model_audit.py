"""Model audit (1 Dec, Luke: "inspect every single model's parts"): one GLB per Blender process, measured and drawn.

  /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P tools/blender/model_audit.py -- art/models/x.glb OUTDIR [--no-render]

Per mesh part (each visible mesh node; `-colonly` colliders are listed apart, `__far` silhouettes measured but not ray-scanned
when a near mesh exists): triangles; open (boundary) and non-manifold edges; winding seams (an edge whose two faces disagree);
inverted faces (in a CLOSED island, faces that point into its volume: negative signed volume, or against the island's consistent
winding); degenerate (area ~0) and sliver triangles (aspect = longest edge^2 / (2 area) > 20: the 10x cut's wedges);
floating islands (a small piece no other piece comes within 2 cm of); the ray scan (14 directions, hole_scan.py's rules: a ray
whose first hit is a face seen from behind, cards excepted, ground cut at z=0); UVs/material; parts far outside the model's core.
Per file, from the glTF itself: COLOR_0 / COLOR_1 per primitive (the game reads COLOR_0; a uniform white COLOR_0 beside a real
COLOR_1 is W53's wrong slot).
Writes OUTDIR/<key>.json and OUTDIR/<key>.png (6 views: front, back, left, right, top, 3/4 below; back faces magenta, open
edges yellow), key = the path under art/models with '/' -> '__'.
"""
import json
import math
import re
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_splice  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
CARDS = ("flame", "glass", "leaf", "leaves", "grass", "fern", "reed", "water", "glow", "halo", "card", "foliage", "petal", "web", "cloth", "sail",
         "banner", "flag")   # drawn two-sided (w2_cloth, the glow and leaf shaders): seen from behind by design
SLIVER = 20.0
RES = int(os.environ.get("AUDIT_RES", "384"))   # AUDIT_RES=1024 for a sheet to read zoomed


def is_card(name):
    n = name.lower()
    return any(c in n for c in CARDS)


def is_collider(name):
    n = name.lower()
    return "colonly" in n or n.endswith("-col") or "_col." in n


def gltf_pass(path):
    """Colour slots, UVs and materials per mesh node, read from the file (no Blender round trip)."""
    j, binb = glb_splice.parse(open(path, "rb").read())
    mats = j.get("materials", [])
    out = {}
    for n in j.get("nodes", []):
        if "mesh" not in n:
            continue
        m = j["meshes"][n["mesh"]]
        rec = out.setdefault(n.get("name", "?"), {"prims": 0, "no_uv": 0, "no_mat": 0, "c0": 0, "c1": 0, "white_c0": 0,
                                                    "double_sided": 0})
        for p in m["primitives"]:
            a = p["attributes"]
            rec["prims"] += 1
            rec["no_uv"] += "TEXCOORD_0" not in a
            rec["no_mat"] += "material" not in p
            if "material" in p and mats[p["material"]].get("doubleSided"):
                rec["double_sided"] += 1
            if "COLOR_0" in a:
                rec["c0"] += 1
                if "COLOR_1" in a:
                    rec["c1"] += 1
                    v0 = np.array(glb_splice.acc_values(j, binb, a["COLOR_0"]), dtype=np.float64)
                    v1 = np.array(glb_splice.acc_values(j, binb, a["COLOR_1"]), dtype=np.float64)
                    ct = j["accessors"][a["COLOR_0"]]["componentType"]
                    if ct != 5126:
                        v0 = v0 / (255.0 if ct == 5121 else 65535.0)
                    ct1 = j["accessors"][a["COLOR_1"]]["componentType"]
                    if ct1 != 5126:
                        v1 = v1 / (255.0 if ct1 == 5121 else 65535.0)
                    if v0.size and v0.min() > 0.98 and v1.size and v1.std() > 0.01:
                        rec["white_c0"] += 1
    return out


def measure(o, dg):
    """Topology numbers for one mesh object in world space; returns (record, world tris array, island per tri, open edge segs)."""
    ev = o.evaluated_get(dg)
    me = ev.to_mesh()
    me.transform(o.matrix_world)
    if o.matrix_world.determinant() < 0:
        me.flip_normals()
    me.calc_loop_triangles()
    nt = len(me.loop_triangles)
    rec = {"tris": nt}
    if nt == 0:
        ev.to_mesh_clear()
        return rec, None, None, []
    co = np.empty(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    tv = np.empty(nt * 3, dtype=np.int64)
    me.loop_triangles.foreach_get("vertices", tv)
    tv = tv.reshape(-1, 3)
    p0, p1, p2 = co[tv[:, 0]], co[tv[:, 1]], co[tv[:, 2]]
    cr = np.cross(p1 - p0, p2 - p0)
    area = 0.5 * np.linalg.norm(cr, axis=1)
    l2 = np.maximum.reduce([((p1 - p0) ** 2).sum(1), ((p2 - p1) ** 2).sum(1), ((p0 - p2) ** 2).sum(1)])
    tot = float(area.sum())
    degen = area < 1e-8
    aspect = np.where(degen, 0.0, l2 / np.maximum(2.0 * area, 1e-20))
    sliv = (~degen) & (aspect > SLIVER)
    rec["area"] = round(tot, 3)
    rec["degenerate"] = int(degen.sum())
    rec["slivers"] = int(sliv.sum())
    rec["sliver_pct"] = round(100.0 * sliv.sum() / nt, 2)
    rec["sliver_area_pct"] = round(100.0 * float(area[sliv].sum()) / max(tot, 1e-12), 2)
    lo, hi = co[np.unique(tv)].min(0), co[np.unique(tv)].max(0)
    rec["box"] = [[round(float(x), 3) for x in lo], [round(float(x), 3) for x in hi]]
    rec["uv"] = len(me.uv_layers) > 0
    rec["mats"] = [s.material.name if s.material else None for s in o.material_slots]
    # topology on a merged copy (glTF splits vertices at every hard edge and seam)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    bm.normal_update()
    bnd = [e for e in bm.edges if len(e.link_faces) == 1]
    rec["open_edges"] = len(bnd)
    rec["nonmanifold_edges"] = sum(1 for e in bm.edges if len(e.link_faces) > 2)
    rec["winding_seams"] = sum(1 for e in bm.edges if len(e.link_faces) == 2 and not e.is_contiguous)
    segs = [(tuple(e.verts[0].co), tuple(e.verts[1].co)) for e in bnd]
    # islands on the merged mesh: closed ones get the volume test
    bm.faces.ensure_lookup_table()
    seen = set()
    inverted = 0
    closed_n = open_n = 0
    isl_faces = []
    for f0 in bm.faces:
        if f0.index in seen:
            continue
        isl, stack = [], [f0]
        seen.add(f0.index)
        while stack:
            f = stack.pop()
            isl.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        isl_faces.append(isl)
        closed = all(len(e.link_faces) == 2 for f in isl for e in f.edges)
        if not closed:
            open_n += 1
            continue
        closed_n += 1
        c = isl[0].verts[0].co
        vol = 0.0
        for f in isl:
            vs = [v.co - c for v in f.verts]
            for k in range(1, len(vs) - 1):
                vol += vs[0].dot(vs[k].cross(vs[k + 1]))
        seams = sum(1 for f in isl for e in f.edges if not e.is_contiguous) // 2
        if vol < 0.0 and seams == 0:
            inverted += len(isl)                      # the whole closed piece points inward
        elif seams:
            # mixed winding: faces against the majority (by area) of a consistently re-wound copy
            want = {f.index: f.normal.copy() for f in isl}
            sub = bmesh.new()
            vm = {}
            for f in isl:
                for v in f.verts:
                    if v.index not in vm:
                        vm[v.index] = sub.verts.new(v.co)
            fm = []
            for f in isl:
                try:
                    fm.append((f.index, sub.faces.new([vm[v.index] for v in f.verts])))
                except ValueError:
                    pass
            sub.normal_update()
            bmesh.ops.recalc_face_normals(sub, faces=sub.faces[:])
            inverted += sum(1 for fi, nf in fm if nf.normal.dot(want[fi]) < 0.0)
            sub.free()
    rec["islands"] = len(isl_faces)
    rec["closed_islands"] = closed_n
    rec["open_islands"] = open_n
    rec["inverted_faces"] = int(inverted)
    bm.free()
    ev.to_mesh_clear()
    iso = islands_of_tris(tv)
    return rec, (p0, p1, p2, cr, area), iso, segs


def islands_of_tris(tv):
    """Island id per triangle by shared vertex position index (unmerged: used only for the floating test's grouping)."""
    nv = int(tv.max()) + 1
    parent = np.arange(nv)

    def find(x):
        r = x
        while parent[r] != r:
            r = parent[r]
        while parent[x] != r:
            parent[x], x = r, parent[x]
        return r
    for a, b, c in tv.tolist():
        ra, rb, rc = find(a), find(b), find(c)
        if ra != rb:
            parent[ra] = rb
        rc = find(c)
        rb = find(b)
        if rc != rb:
            parent[rc] = rb
    return np.array([find(int(a)) for a in tv[:, 0]], dtype=np.int64)


def dirs14():
    d = [Vector(v) for v in ((1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1))]
    d += [Vector((x, y, z)).normalized() for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    return d


def ray_scan(tris, owner, single, lo, hi, grid=96):
    """{part: [rays hit, rays first hitting a back face]} over 14 directions."""
    p0, p1, p2, nrm = tris
    n = len(owner)
    V = np.stack([p0, p1, p2], 1).reshape(-1, 3)
    bvh = BVHTree.FromPolygons([tuple(x) for x in V.tolist()], [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(n)], all_triangles=True)
    lo, hi = Vector(lo), Vector(hi)
    c = (lo + hi) * 0.5
    rad = (hi - lo).length * 0.5 + 0.05
    ground = 0.0 if lo.z < -0.01 < 0.01 < hi.z else lo.z
    res = {}
    for d in dirs14():
        ray = -d
        u = d.orthogonal().normalized()
        w = d.cross(u).normalized()
        s = 2.0 * rad / grid
        for a in range(grid):
            for b in range(grid):
                o = c + d * (rad + 1.0) + u * (-rad + (a + 0.5) * s) + w * (-rad + (b + 0.5) * s)
                if o.z < ground + 0.02:
                    continue
                hit = bvh.ray_cast(o, ray, 4.0 * rad + 2.0)
                if hit[0] is None or hit[0].z < ground + 0.01:
                    continue
                fi = hit[2]
                r = res.setdefault(owner[fi], [0, 0])
                r[0] += 1
                if single[fi] and Vector(nrm[fi]).dot(ray) > 0.02:
                    r[1] += 1
    return res


def floating(tris, owner, tri_island, total_area, diag):
    """Small islands (by connectivity within a part) that no other piece in the file comes within tol of."""
    p0, p1, p2, area = tris
    n = len(owner)
    V = np.stack([p0, p1, p2], 1).reshape(-1, 3)
    bvh = BVHTree.FromPolygons([tuple(x) for x in V.tolist()], [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(n)], all_triangles=True)
    keys = np.array([hash((owner[i], int(tri_island[i]))) for i in range(n)], dtype=np.int64)
    order = np.argsort(keys, kind="stable")
    ks = keys[order]
    cuts = np.flatnonzero(np.diff(ks)) + 1
    groups = np.split(order, cuts)
    tol = max(0.02, 0.002 * diag)
    out = []
    for g in groups:
        a = float(area[g].sum())
        if a > 0.02 * total_area or len(g) > 0.1 * n:
            continue
        mine = set(g.tolist())
        pts = V.reshape(-1, 3, 3)[g].reshape(-1, 3)
        if len(pts) > 48:
            pts = pts[np.linspace(0, len(pts) - 1, 48).astype(int)]
        touch = False
        for p in pts:
            for (_co, _n, fi, _d) in bvh.find_nearest_range(Vector(p), tol):
                if fi not in mine:
                    touch = True
                    break
            if touch:
                break
        if not touch:
            c = V.reshape(-1, 3, 3)[g].reshape(-1, 3).mean(0)
            out.append({"part": owner[int(g[0])], "tris": len(g), "area": round(a, 3), "at": [round(float(x), 2) for x in c]})
    return out


# ---------------------------------------------------------------- render

def audit_material(src):
    m = bpy.data.materials.new("_audit_" + (src.name if src else "none"))
    m.use_nodes = True
    m.use_backface_culling = False
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    base = (0.6, 0.6, 0.6, 1.0)
    glow = 0.0
    if src and src.use_nodes:
        for nd in src.node_tree.nodes:
            if nd.type == 'BSDF_PRINCIPLED':
                bc = nd.inputs["Base Color"]
                if not bc.is_linked:
                    base = tuple(bc.default_value)
                es = nd.inputs.get("Emission Strength")
                ec = nd.inputs.get("Emission Color")
                if es is not None and ec is not None and es.default_value > 0 and max(ec.default_value[:3]) > 0.05:
                    glow = 1.0
                    base = tuple(ec.default_value)
                break
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.5
    dotn = nt.nodes.new("ShaderNodeVectorMath")
    dotn.operation = 'DOT_PRODUCT'
    dotn.inputs[1].default_value = Vector((0.35, -0.45, 0.82)).normalized()
    nt.links.new(geo.outputs["Normal"], dotn.inputs[0])
    sh = nt.nodes.new("ShaderNodeMath")       # 0.3 + 0.35 * max(0, N.L) + 0.35 * (1 - facing)
    sh.operation = 'MULTIPLY_ADD'
    sh.inputs[1].default_value = 0.35
    sh.inputs[2].default_value = 0.3
    mx = nt.nodes.new("ShaderNodeMath")
    mx.operation = 'MAXIMUM'
    mx.inputs[1].default_value = 0.0
    nt.links.new(dotn.outputs["Value"], mx.inputs[0])
    nt.links.new(mx.outputs[0], sh.inputs[0])
    fac = nt.nodes.new("ShaderNodeMath")
    fac.operation = 'MULTIPLY_ADD'
    fac.inputs[1].default_value = -0.35
    fac.inputs[2].default_value = 0.35
    nt.links.new(lw.outputs["Facing"], fac.inputs[0])
    tot = nt.nodes.new("ShaderNodeMath")
    tot.operation = 'ADD'
    nt.links.new(sh.outputs[0], tot.inputs[0])
    nt.links.new(fac.outputs[0], tot.inputs[1])
    if glow:
        tot.inputs[1].default_value = 1.0
        nt.links.remove(tot.inputs[1].links[0])
    # lift dark albedo so dark planks still show their shape
    b = Vector(base[:3])
    if max(b) < 0.25:
        b = b * (0.25 / max(max(b), 1e-3)) if max(b) > 0 else Vector((0.25, 0.25, 0.25))
    col = nt.nodes.new("ShaderNodeMix")
    col.data_type = 'RGBA'
    col.blend_type = 'MULTIPLY'
    col.inputs[0].default_value = 1.0
    col.inputs[6].default_value = (b.x, b.y, b.z, 1.0)
    comb = nt.nodes.new("ShaderNodeCombineColor")
    for k in range(3):
        nt.links.new(tot.outputs[0], comb.inputs[k])
    nt.links.new(comb.outputs[0], col.inputs[7])
    back = nt.nodes.new("ShaderNodeMix")
    back.data_type = 'RGBA'
    nt.links.new(geo.outputs["Backfacing"], back.inputs[0])
    nt.links.new(col.outputs[2], back.inputs[6])
    back.inputs[7].default_value = (1.0, 0.0, 1.0, 1.0)
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(back.outputs[2], em.inputs["Color"])
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def render_sheet(objs, segs, lo, hi, png):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items] else 'BLENDER_EEVEE'   # (Blender 5 dropped _NEXT)
    try:
        sc.eevee.taa_render_samples = 4
    except AttributeError:
        pass
    sc.render.resolution_x = sc.render.resolution_y = RES
    sc.render.film_transparent = False
    sc.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new("_audit_world")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.035, 0.045, 1.0)
    sc.world = w
    for o in bpy.context.scene.objects:
        o.hide_render = o.type == 'MESH' and o not in objs
    cache = {}
    for o in objs:
        for s in o.material_slots:
            k = s.material.name if s.material else None
            if k not in cache:
                cache[k] = audit_material(s.material)
            s.link = 'OBJECT'
            s.material = cache[k]
        if not o.material_slots:
            o.data.materials.append(audit_material(None))
    lo, hi = Vector(lo), Vector(hi)
    c = (lo + hi) * 0.5
    diag = max((hi - lo).length, 0.05)
    if segs:
        me = bpy.data.meshes.new("_open")
        vs, es = [], []
        for a, b in segs:
            es.append((len(vs), len(vs) + 1))
            vs += [a, b]
        me.from_pydata(vs, es, [])
        eo = bpy.data.objects.new("_open", me)
        sc.collection.objects.link(eo)
        bpy.ops.object.select_all(action='DESELECT')
        bpy.context.view_layer.objects.active = eo
        eo.select_set(True)
        bpy.ops.object.convert(target='CURVE')
        eo.data.bevel_depth = diag * 0.0007
        ym = bpy.data.materials.new("_yellow")
        ym.use_nodes = True
        nt = ym.node_tree
        for nd in list(nt.nodes):
            nt.nodes.remove(nd)
        e = nt.nodes.new("ShaderNodeEmission")
        e.inputs["Color"].default_value = (1.0, 0.9, 0.0, 1.0)
        e.inputs["Strength"].default_value = 1.0
        ou = nt.nodes.new("ShaderNodeOutputMaterial")
        nt.links.new(e.outputs[0], ou.inputs["Surface"])
        eo.data.materials.append(ym)
    cam_d = bpy.data.cameras.new("_cam")
    cam_d.type = 'ORTHO'
    cam = bpy.data.objects.new("_cam", cam_d)
    sc.collection.objects.link(cam)
    sc.camera = cam
    views = [("front", (0, -1, 0)), ("back", (0, 1, 0)), ("left", (-1, 0, 0)), ("right", (1, 0, 0)), ("top", (0, 0, 1)),
             ("below34", (0.7, -0.7, -0.6))]
    tiles = []
    tmpdir = os.environ.get("TMPDIR", "/tmp")
    ext = hi - lo
    for nm, d in views:
        d = Vector(d).normalized()
        cam.location = c + d * (diag * 2.0)
        up = Vector((0, 1, 0)) if abs(d.z) > 0.99 else Vector((0, 0, 1))
        cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler() if abs(d.z) < 0.99 else Matrix.Identity(3).to_euler()
        if abs(d.z) > 0.99:
            cam.rotation_euler = (0, 0, 0) if d.z > 0 else (math.pi, 0, 0)
        # ortho scale: the box's projected extent on the view plane
        rm = cam.rotation_euler.to_matrix()
        right, upv = rm.col[0], rm.col[1]
        corners = [Vector((x, y, z)) for x in (lo.x, hi.x) for y in (lo.y, hi.y) for z in (lo.z, hi.z)]
        span = max(max(abs((p - c).dot(right)) for p in corners), max(abs((p - c).dot(upv)) for p in corners))
        cam_d.ortho_scale = max(span * 2.15, 0.05)
        cam_d.clip_start = 0.001
        cam_d.clip_end = diag * 5.0
        f = os.path.join(tmpdir, "model_audit_%d_%s.png" % (os.getpid(), nm))
        sc.render.filepath = f
        bpy.ops.render.render(write_still=True)
        img = bpy.data.images.load(f)
        px = np.empty(RES * RES * 4, dtype=np.float32)
        img.pixels.foreach_get(px)
        tiles.append(px.reshape(RES, RES, 4))
        bpy.data.images.remove(img)
        os.remove(f)
    rows = [np.concatenate(tiles[0:3], 1), np.concatenate(tiles[3:6], 1)]
    sheet = np.concatenate([rows[1], rows[0]], 0)        # pixels run bottom-up: the first row on top
    out = bpy.data.images.new("_sheet", RES * 3, RES * 2)
    out.pixels.foreach_set(sheet.ravel())
    out.filepath_raw = png
    out.file_format = 'PNG'
    out.save()


def main():
    a = sys.argv[sys.argv.index("--") + 1:]
    path = os.path.abspath(a[0])
    outdir = a[1]
    do_render = "--no-render" not in a
    rel = os.path.relpath(path, os.path.join(ROOT, "art", "models"))
    key = rel[:-4].replace("/", "__")
    os.makedirs(outdir, exist_ok=True)
    rep = {"file": rel, "parts": {}, "colliders": {}}
    rep["gltf"] = gltf_pass(path)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path, merge_vertices=False, import_shading='NORMALS')
    dg = bpy.context.evaluated_depsgraph_get()
    meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    vis = [o for o in meshes if not is_collider(o.name)]
    near = [o for o in vis if "__far" not in o.name and not o.name.endswith("_far") and not re.search(r"(^|_)LOD[1-9]", o.name)
            and not o.name.startswith("IMP")]
    scan_objs = near or vis
    T = [[], [], [], [], []]
    owner, single, tisl = [], [], []
    segs_all = []
    for o in meshes:
        rec, tri, isl, segs = measure(o, dg)
        if is_collider(o.name):
            rep["colliders"][o.name] = {k: rec.get(k) for k in ("tris", "open_edges", "inverted_faces", "winding_seams")}
            continue
        rep["parts"][o.name] = rec
        if tri is None or o not in scan_objs:
            continue
        segs_all += segs
        p0, p1, p2, cr, area = tri
        nrm = cr / np.maximum(np.linalg.norm(cr, axis=1), 1e-20)[:, None]
        keep = area > 1e-12
        sides = not is_card(o.name)
        mi = []
        for k, s in enumerate(o.material_slots):
            mi.append(not (s.material is not None and is_card(s.material.name)))
        # per-triangle material index for the card test
        me = o.data
        me.calc_loop_triangles()
        tm = np.empty(len(me.loop_triangles), dtype=np.int64)
        me.loop_triangles.foreach_get("material_index", tm)
        if len(tm) != len(area):
            tm = np.zeros(len(area), dtype=np.int64)
        for arr, v in zip(T, (p0, p1, p2, nrm, area)):
            arr.append(v[keep])
        owner += [o.name] * int(keep.sum())
        single += [sides and (mi[int(t)] if int(t) < len(mi) else True) for t in tm[keep]]
        tisl.append(isl[keep])
    if owner:
        P0, P1, P2, N, A = (np.concatenate(x) for x in T)
        lo = np.minimum.reduce([P0.min(0), P1.min(0), P2.min(0)])
        hi = np.maximum.reduce([P0.max(0), P1.max(0), P2.max(0)])
        diag = float(np.linalg.norm(hi - lo))
        rs = ray_scan((P0, P1, P2, N), owner, single, lo, hi)
        allh = sum(v[0] for v in rs.values())
        allb = sum(v[1] for v in rs.values())
        rep["rays"] = allh
        rep["back_rays"] = allb
        rep["back_pct"] = round(100.0 * allb / max(allh, 1), 2)
        for nm, (h, b) in rs.items():
            rep["parts"][nm]["rays"] = h
            rep["parts"][nm]["back_rays"] = b
            rep["parts"][nm]["back_pct"] = round(100.0 * b / max(h, 1), 2)
        rep["floating"] = floating((P0, P1, P2, A), owner, np.concatenate(tisl), float(A.sum()), diag)
        # the core: parts holding 95% of the area; a part whose box misses it (grown by a quarter of its size) is far out
        parts = sorted(((r.get("area", 0.0), n) for n, r in rep["parts"].items() if r.get("box") and n in set(owner)), reverse=True)
        tot = sum(a for a, _ in parts)
        acc, core = 0.0, []
        for ar, n in parts:
            core.append(rep["parts"][n]["box"])
            acc += ar
            if acc >= 0.95 * tot:
                break
        clo = np.min([b[0] for b in core], 0)
        chi = np.max([b[1] for b in core], 0)
        g = 0.25 * np.linalg.norm(chi - clo) + 0.05
        rep["far_out"] = [n for n, r in rep["parts"].items() if r.get("box") and n in set(owner) and
                          (np.any(np.array(r["box"][0]) > chi + g) or np.any(np.array(r["box"][1]) < clo - g))]
        rep["box"] = [[round(float(x), 2) for x in lo], [round(float(x), 2) for x in hi]]
        if do_render:
            png = os.path.join(outdir, key + ".png")
            try:
                render_sheet([o for o in scan_objs], segs_all, lo, hi, png)
                rep["sheet"] = os.path.relpath(png, ROOT)
            except Exception as ex:  # the numbers still count without a picture
                rep["render_error"] = str(ex)
    with open(os.path.join(outdir, key + ".json"), "w") as f:
        json.dump(rep, f, indent=1)
    print("MODEL_AUDIT", rel, rep.get("back_pct"), len(rep["parts"]))


if __name__ == "__main__":   # closeup.py imports the renderer
    main()
