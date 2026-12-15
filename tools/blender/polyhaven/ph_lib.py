"""Poly Haven scans (CC0) made into game models (14 Dec; docs/DECISIONS.md, assets/provenance.csv).

The sources are NOT in the repository: each is a folder polyhaven_<id>/ (<id>_2k.gltf, its .bin and textures/) under --src
(default ~/UmbralDownloads), downloaded from https://polyhaven.com/a/<id>. They are data: this script only reads them.

The hand, the same for every model:
  load      the glTF, world transforms applied, verts welded (the file splits them along UV seams: a collapse would open them)
  low       a collapse-decimated copy at the game's budget, ON THE SCAN'S OWN UVS (one unwrap, no second seam set)
  fit       low and high moved and scaled together onto the shipped model's box, so footprint, pivot and collision stay
  bake      high -> low, CPU Cycles, into the low's UVs: base colour and the scan's AO/roughness/metal picture (emission bakes:
            a DIFFUSE bake drops the colour of metal), ray-traced AO over a floor, tangent normals. The raw bakes go to --raw
  grade     raw -> the game's pictures: albedo x k in linear light (a scan reads ~2.5x brighter than the game's night palette),
            ORM = (traced AO x the scan's AO, roughness, metal)
Frame as everywhere: Blender (x, y, z) = the game's (x, -z, y); 1 BU = 1 m.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(name, default=None):
    return args[args.index(name) + 1] if name in args else default


SRC = os.path.expanduser(arg("--src", "~/UmbralDownloads"))
RAW = os.path.expanduser(arg("--raw", os.path.join(ROOT, "art", "blender", "polyhaven", "raw")))
# (--props-out / --tex-out: a staging folder, so a run can be looked at before the game's files are replaced)
PROPS = os.path.expanduser(arg("--props-out", os.path.join(ROOT, "art", "models", "props")))
TEX_PROPS = os.path.expanduser(arg("--tex-out", os.path.join(ROOT, "art", "textures", "props_w2")))


DRY = "--dry" in args                    # geometry and files only: no bake (a quick check of a recipe's shapes and names)


def log(*a):
    print("PH", *a, flush=True)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = 'METRIC'
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.use_denoising = False
    w = bpy.data.worlds.new("ph_world")
    w.light_settings.distance = 0.6               # the traced AO's reach: contact and crevice, not the whole prop
    sc.world = w
    os.makedirs(RAW, exist_ok=True)
    return sc


def only(objs, active=None):
    bpy.context.view_layer.update()               # (an object removed since leaves a None in the layer's list until then)
    for o in bpy.context.view_layer.objects:
        if o is not None:
            o.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or objs[0]


def tris(o):
    return sum(len(p.vertices) - 2 for p in o.data.polygons)


def bbox(objs):
    lo = Vector((1e9, 1e9, 1e9))
    hi = -lo
    for o in objs:
        for v in o.data.vertices:
            p = o.matrix_world @ v.co
            lo = Vector((min(lo.x, p.x), min(lo.y, p.y), min(lo.z, p.z)))
            hi = Vector((max(hi.x, p.x), max(hi.y, p.y), max(hi.z, p.z)))
    return lo, hi


def import_gltf(path, weld=False):
    """Mesh objects of a glTF/GLB with their world transforms applied (parents and empties dropped)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path, merge_vertices=weld)
    bpy.context.view_layer.update()
    new = [o for o in bpy.data.objects if o not in before]
    return new


def apply_world(new):
    out = []
    mats = {o: o.matrix_world.copy() for o in new}
    for o in new:
        if o.type != 'MESH':
            continue
        o.data = o.data.copy()
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        o.data.transform(mats[o])
        if mats[o].determinant() < 0:
            o.data.flip_normals()
        o.data.update()
        out.append(o)
    for o in new:
        if o.type != 'MESH':
            bpy.data.objects.remove(o, do_unlink=True)
    return out


def load(asset, pose=None):
    """The scan's mesh objects (its materials on them, textures from its folder). `pose`: a callback on the raw nodes before
    the transforms are applied (closing a cabinet's doors)."""
    new = import_gltf(os.path.join(SRC, "polyhaven_" + asset, asset + "_2k.gltf"), weld=True)
    if pose is not None:
        pose({o.name: o for o in new})
        bpy.context.view_layer.update()
    out = apply_world(new)
    log("loaded", asset, {o.name: tris(o) for o in out})
    return out


def dup(o, name=None):
    c = o.copy()
    c.data = o.data.copy()
    if name:
        c.name = name
        c.data.name = name
    bpy.context.scene.collection.objects.link(c)
    return c


def join(objs, name):
    only(objs, objs[0])
    if len(objs) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    return o


def xform(objs, m):
    for o in objs:
        o.data.transform(m)
        o.data.update()


def fit_matrix(lo, hi, to_lo, to_hi, uniform=None):
    """Box (lo, hi) onto box (to_lo, to_hi): per-axis scale, or one scale (`uniform`: 'x' | 'y' | 'z' | a number) with the
    centre in x/y and the floor in z kept."""
    s = Vector(((to_hi.x - to_lo.x) / (hi.x - lo.x), (to_hi.y - to_lo.y) / (hi.y - lo.y), (to_hi.z - to_lo.z) / (hi.z - lo.z)))
    if uniform is not None:
        k = uniform if isinstance(uniform, (int, float)) else getattr(s, uniform)
        s = Vector((k, k, k))
    c0 = Vector(((lo.x + hi.x) * 0.5, (lo.y + hi.y) * 0.5, lo.z))
    c1 = Vector(((to_lo.x + to_hi.x) * 0.5, (to_lo.y + to_hi.y) * 0.5, to_lo.z))
    return Matrix.Translation(c1) @ Matrix.Diagonal((s.x, s.y, s.z, 1.0)) @ Matrix.Translation(-c0)


def weld(o, dist=1e-5):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()


def shade(o, sharp_deg=50.0):
    only([o])
    try:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    except RuntimeError:
        pass
    for p in o.data.polygons:
        p.use_smooth = True
    o.data.set_sharp_from_angle(angle=math.radians(sharp_deg))
    o.data.update()


def decimate(o, target, sharp=50.0):
    """Collapse to `target` triangles (triangulated either way: the bake's tangents are the game's), smooth with hard edges."""
    weld(o)
    n = tris(o)
    only([o])
    if n > target:
        md = o.modifiers.new("dec", 'DECIMATE')
        md.ratio = target / n
        md.use_collapse_triangulate = True
    else:
        md = o.modifiers.new("tri", 'TRIANGULATE')
    bpy.ops.object.modifier_apply(modifier=md.name)
    shade(o, sharp)
    log("decimated", o.name, n, "->", tris(o))
    return o


def drop_hidden(o, rays=24, min_area=0.15, reach=20.0, leak=2):
    """Faces no ray can leave from are deleted before the collapse, so the budget goes to what can be seen: a barrel's inside,
    the shelves behind a cupboard's shut doors. A face counts only when its middle AND a point near each corner are shut in (a
    stave that runs out from under a hoop stays whole: judged by its middle alone, the first build cut triangles out of the
    barrel between its hoops), and only islands of them over `min_area` m2 go (the strip under a hoop, a crevice's floor stay).
    `leak`: rays of a face's 96 that may get out and it still counts (the slits between a barrel's staves). Returns the count."""
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    bm.normal_update()
    tree = BVHTree.FromBMesh(bm)
    dirs = []
    g = math.pi * (3.0 - math.sqrt(5.0))
    for i in range(rays):
        z = 0.05 + 0.95 * (i + 0.5) / rays
        r = math.sqrt(max(1.0 - z * z, 0.0))
        dirs.append(Vector((math.cos(g * i) * r, math.sin(g * i) * r, z)))
    up = Vector((0.0, 0.0, 1.0))
    hidden = set()
    for f in bm.faces:
        n = f.normal
        if n.length < 0.5:
            continue
        c = f.calc_center_median()
        q = up.rotation_difference(n).to_matrix()
        free = 0
        for p in [c] + [c.lerp(v.co, 0.85) for v in f.verts]:
            p = p + n * 1e-4
            for d in dirs:
                if tree.ray_cast(p, q @ d, reach)[0] is None:
                    free += 1
            if free > leak:
                break
        if free <= leak:
            hidden.add(f)
    drop = []
    seen = set()
    for f in hidden:
        if f in seen:
            continue
        isle = [f]
        seen.add(f)
        k = 0
        while k < len(isle):
            for e in isle[k].edges:
                for g2 in e.link_faces:
                    if g2 in hidden and g2 not in seen:
                        seen.add(g2)
                        isle.append(g2)
            k += 1
        if sum(x.calc_area() for x in isle) >= min_area:
            drop.extend(isle)
    n = len(drop)
    if n:
        bmesh.ops.delete(bm, geom=drop, context='FACES')
        bm.to_mesh(o.data)
        o.data.update()
    bm.free()
    log("hidden faces dropped", o.name, n)
    return n


def open_edges(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    n = sum(1 for e in bm.edges if len(e.link_faces) == 1)
    bm.free()
    return n


def close_small_holes(o, max_edges=6):
    """Pinch every small open ring (a lost triangle, a cut twig end) to a point: no new face, so nothing new to unwrap."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    left = {e for e in bm.edges if len(e.link_faces) == 1}
    closed = 0
    while left:
        ring, stack = set(), [left.pop()]
        while stack:
            e = stack.pop()
            ring.add(e)
            for v in e.verts:
                for f in v.link_edges:
                    if f in left:
                        left.discard(f)
                        stack.append(f)
        if len(ring) > max_edges:
            continue
        vs = list({v for e in ring for v in e.verts})
        c = Vector((0.0, 0.0, 0.0))
        for v in vs:
            c += v.co
        bmesh.ops.pointmerge(bm, verts=vs, merge_co=c / len(vs))
        closed += 1
        left = {e for e in left if e.is_valid}
    if closed:
        bm.normal_update()
        bm.to_mesh(o.data)
        o.data.update()
        log("small holes closed", o.name, closed)
    bm.free()
    return closed


def white(o, name="Col"):
    """White vertex colour: the baked prop material multiplies its albedo by it (the game writes dirt and paint into it)."""
    me = o.data
    while me.color_attributes:
        me.color_attributes.remove(me.color_attributes[0])
    ca = me.color_attributes.new(name, 'FLOAT_COLOR', 'CORNER')
    ca.data.foreach_set("color", np.ones(len(me.loops) * 4, dtype=np.float32))
    me.color_attributes.active_color = ca
    me.color_attributes.render_color_index = 0


# --- bake --------------------------------------------------------------------------------------------------------

def _principled(mat):
    return next((n for n in mat.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None) if mat and mat.use_nodes else None


def _image_behind(sock):
    for l in sock.links:
        n = l.from_node
        if n.type == 'TEX_IMAGE':
            return n
        for i in n.inputs:
            r = _image_behind(i)
            if r is not None:
                return r
    return None


def _route(his, what):
    """Every source material shows one of its pictures as emission (`what`: Base Color | Roughness: the picture behind that
    socket, whole: the AO/roughness/metal picture comes with all three channels). Returns the undo."""
    undo = []
    seen = set()
    for h in his:
        for m in h.data.materials:
            bs = _principled(m)
            if bs is None or m in seen:
                continue
            seen.add(m)
            nt = m.node_tree
            out = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL' and n.is_active_output)
            img = _image_behind(bs.inputs[what])
            em = nt.nodes.new("ShaderNodeEmission")
            if img is not None:
                nt.links.new(img.outputs["Color"], em.inputs["Color"])
            else:
                v = bs.inputs[what].default_value
                em.inputs["Color"].default_value = (v, v, v, 1.0) if isinstance(v, float) else tuple(v)
            old = out.inputs["Surface"].links[0].from_socket
            nt.links.new(em.outputs[0], out.inputs["Surface"])
            undo.append((nt, out, old, em))

    def back():
        for nt, out, old, em in undo:
            nt.links.new(old, out.inputs["Surface"])
            nt.nodes.remove(em)
    return back


def has_arm(his):
    """True when the scan's roughness picture is an ARM (AO red, roughness green, metal blue), not a grey roughness map."""
    for h in his:
        for m in h.data.materials:
            bs = _principled(m)
            if bs is None:
                continue
            n = _image_behind(bs.inputs["Roughness"])
            if n is not None and n.image is not None:
                return "_arm_" in os.path.basename(n.image.filepath)
    return False


def floor(z=0.0, size=40.0):
    me = bpy.data.meshes.new("ph_floor")
    me.from_pydata([(-size, -size, z), (size, -size, z), (size, size, z), (-size, size, z)], [], [(0, 1, 2, 3)])
    o = bpy.data.objects.new("ph_floor", me)
    bpy.context.scene.collection.objects.link(o)
    return o


def bake(lo, his, name, size, cage, ray=None, margin=16, ao_samples=64, ground=0.0, more=()):
    """high -> low into the low's UVs: RAW/<name>_{albedo,arm,ao,normal}.png. `ground`: the floor's height for the AO (None: none).
    `more`: further targets [(low, cage, ray)] baked into the same pictures after `lo` (a hand-made far LOD on its own corner
    of the atlas)."""
    sc = bpy.context.scene
    sc.render.bake.margin = margin
    imgs = {}
    for k in ("albedo", "arm", "ao", "normal"):
        im = bpy.data.images.new("%s_%s" % (name, k), size, size, alpha=False)
        if k != "albedo":
            im.colorspace_settings.name = 'Non-Color'
        imgs[k] = im
    mat = bpy.data.materials.new("phbake_" + name)
    mat.use_nodes = True
    tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
    mat.node_tree.nodes.active = tn
    targets = [(lo, cage, ray if ray is not None else cage * 4.0)] + [tuple(t) for t in more]
    for t, _, _ in targets:
        t.data.materials.clear()
        t.data.materials.append(mat)
    if DRY:
        return has_arm(his)
    gp = floor(ground) if ground is not None else None
    for o in bpy.data.objects:
        o.hide_render = o not in his

    def go(kind, key, samples, **kw):
        tn.image = imgs[key]
        sc.cycles.samples = samples
        for i, (t, cg, ry) in enumerate(targets):
            for u, _, _ in targets:
                u.hide_render = u is not t                  # (a low that is not this pass's target must not shade the scan)
            only(list(his) + [t], t)
            bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=cg, max_ray_distance=ry, margin=margin,
                                use_clear=(i == 0), **kw)

    back = _route(his, "Base Color")
    go('EMIT', "albedo", 4)
    back()
    back = _route(his, "Roughness")
    go('EMIT', "arm", 4)
    back()
    go('NORMAL', "normal", 4, normal_space='TANGENT')
    if gp is not None:
        gp.hide_render = False
    go('AO', "ao", ao_samples)
    for k, im in imgs.items():
        im.filepath_raw = os.path.join(RAW, "%s_%s.png" % (name, k))
        im.file_format = 'PNG'
        im.save()
    if gp is not None:
        bpy.data.objects.remove(gp, do_unlink=True)
    log("baked", name, size, "cage", round(cage, 4), "arm" if has_arm(his) else "rough only")
    return has_arm(his)


# --- pictures ----------------------------------------------------------------------------------------------------

def read_png(path):
    """(h, w, 4) float, the stored values (no colour transform), row 0 = the image's bottom (Blender's order)."""
    im = bpy.data.images.load(path, check_existing=False)
    im.colorspace_settings.name = 'Non-Color'
    w, h = im.size
    a = np.empty(w * h * 4, dtype=np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    return a.reshape(h, w, 4)


def write_png(path, arr, srgb=False):
    h, w = arr.shape[:2]
    out = np.ones((h, w, 4), dtype=np.float32)
    out[..., :arr.shape[2]] = np.clip(arr, 0.0, 1.0)
    im = bpy.data.images.new(os.path.basename(path), w, h, alpha=False)
    im.colorspace_settings.name = 'sRGB' if srgb else 'Non-Color'
    im.pixels.foreach_set(out.ravel())
    im.filepath_raw = path
    im.file_format = 'PNG'
    sc = bpy.context.scene
    sc.render.image_settings.color_mode = 'RGB'
    im.save()
    bpy.data.images.remove(im)


def to_lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1.0 / 2.4) - 0.055)


def half(a):
    """Box-filter a (h, w, c) picture to half its size."""
    h, w = a.shape[0] // 2 * 2, a.shape[1] // 2 * 2
    a = a[:h, :w]
    return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) * 0.25


def graded(raw_albedo, k=0.45, sat=0.9, tint=(1.0, 1.0, 1.0)):
    """The scan's base colour in the game's palette: x k in linear light, a little colour taken out, an optional tint."""
    lin = to_lin(raw_albedo[..., :3]) * k * np.array(tint, dtype=np.float32)
    lum = (lin * np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)).sum(axis=2, keepdims=True)
    lin = lum + (lin - lum) * sat
    # a shoulder: a dark scan lifted by k > 1 (the cupboard's walnut x2.2) must not blow its brass and its pale chips out
    knee, top = 0.25, 0.5
    lin = np.where(lin <= knee, lin, knee + (top - knee) * (1.0 - np.exp(-(lin - knee) / (top - knee))))
    return to_srgb(np.clip(lin, 0.0, 1.0))


def stats(raw_albedo, ao):
    m = ao[..., 0] > 0.02
    lin = to_lin(raw_albedo[..., :3])[m] if m.any() else to_lin(raw_albedo[..., :3]).reshape(-1, 3)
    return [round(float(x), 4) for x in lin.mean(axis=0)]


def grade(name, k=0.45, sat=0.9, tint=(1.0, 1.0, 1.0), arm=True, metal=True, ao_mix=0.6, rough_min=0.3, rough_k=1.0, out_dir=None,
          out_name=None, shrink=0, blue="metal", metal_k=0.6, ao_k=0.4):
    """RAW/<name>_* -> <out_dir>/<out_name>_{albedo,normal,orm}.png (`shrink`: halvings of the raw size; `blue`: the ORM's third
    channel, the scan's metal or, for the flora's bark shader, a cavity from the scan's AO). `metal_k`: a full metal has nothing
    to reflect in the night and draws black (the kit's iron is 0.4, the baked easy families' 0.6), so the scan's metal is held
    to it. `ao_k`: how much of the baked occlusion the ORM keeps. The night is lit by its ambient almost alone and the material
    takes that times the AO: the first pass wrote the bake whole (0.34-0.6 over a prop, where the kit's own ORMs hold 0.96-1.0)
    and every scan drew at a third to a half of its albedo, the cupboard black in the crypt (the after stills, 14 Dec)."""
    out_dir = out_dir or TEX_PROPS
    out_name = out_name or name
    alb = read_png(os.path.join(RAW, name + "_albedo.png"))
    a = read_png(os.path.join(RAW, name + "_arm.png"))
    ao = read_png(os.path.join(RAW, name + "_ao.png"))
    nrm = read_png(os.path.join(RAW, name + "_normal.png"))
    log("grade", name, "raw albedo mean (linear)", stats(alb, ao), "k", k)
    col = graded(alb, k, sat, tint)
    orm = np.ones(alb.shape[:2] + (3,), dtype=np.float32)
    if arm:
        orm[..., 0] = ao[..., 0] * (1.0 - ao_mix + ao_mix * a[..., 0])
        orm[..., 1] = np.clip(a[..., 1] * rough_k, rough_min, 1.0)
        orm[..., 2] = a[..., 2] * metal_k if metal else 0.0
        if blue == "cavity":
            orm[..., 2] = np.clip((1.0 - a[..., 0]) * 1.6, 0.0, 1.0)
    else:
        orm[..., 0] = ao[..., 0]
        orm[..., 1] = np.clip(a[..., 0] * rough_k, rough_min, 1.0)
        orm[..., 2] = 0.0
    orm[..., 0] = 1.0 - ao_k * (1.0 - orm[..., 0])
    n = nrm[..., :3]
    for _ in range(shrink):
        col, orm, n = to_srgb(half(to_lin(col))), half(orm), half(n)
    os.makedirs(out_dir, exist_ok=True)
    write_png(os.path.join(out_dir, out_name + "_albedo.png"), col, srgb=True)
    write_png(os.path.join(out_dir, out_name + "_orm.png"), orm)
    write_png(os.path.join(out_dir, out_name + "_normal.png"), n)
    log("graded", out_name, col.shape[0], "px ->", out_dir)


# --- the shipped model's parts, export -------------------------------------------------------------------------------

def shipped(path, keep):
    """Objects of a shipped GLB whose name `keep(name)` accepts (its collision, the parts that stay); the rest is dropped."""
    new = apply_world(import_gltf(path))
    out = []
    for o in new:
        if keep(o.name):
            out.append(o)
        else:
            bpy.data.objects.remove(o, do_unlink=True)
    return out


def shipped_box(path, pick=None):
    """The box of a shipped GLB's drawn meshes (`pick(name)` narrows them); the file is left as it was."""
    new = apply_world(import_gltf(path))
    vis = [o for o in new if "-colonly" not in o.name and (pick is None or pick(o.name))]
    lo, hi = bbox(vis)
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    return lo, hi


def named(o, name):
    """Give `o` exactly this node name (whatever holds it now is renamed away)."""
    other = bpy.data.objects.get(name)
    if other is not None and other is not o:
        other.name = name + "_old"
    o.name = name
    o.data.name = name
    return o


def export(objs, path, vertex_color=True, tangents=False):
    only(objs, objs[0])
    kw = dict(filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
              export_materials='EXPORT', export_image_format='NONE', export_normals=True, export_texcoords=True,
              export_tangents=tangents, export_animations=False, export_skins=False, export_morph=False, export_extras=False,
              export_cameras=False, export_lights=False)
    if vertex_color:
        kw.update(export_vertex_color='ACTIVE', export_all_vertex_colors=False)
    bpy.ops.export_scene.gltf(**kw)
    log("exported", path, os.path.getsize(path) // 1024, "KB",
        {o.name: tris(o) for o in objs if o.type == 'MESH'})
