"""The Realm's rock library, built headless one stage per process (docs/world_aaa/rocks_blender.md):

  tools/blender/run_guarded.sh blender -b -P tools/blender/rocks/rocks.py -- --family boulders --stage build
  stages: build   base forms + live sculpt stacks (the HIGH), LOD0 decimated from the high, atlas unwrap, LOD1/2, convex
                  hull -> art/blender/rocks/<family>.blend
          bake    CPU Cycles, high -> LOD0, one atlas per family: normal, AO, masks (cavity, moss, lichen), tone
                  -> art/models/rocks/<family>_n.png (RG normal, B tone), <family>_m.png (R AO, G cavity, B moss, A lichen)
          export  LOD0/1/2 + hull per variant -> art/models/rocks/<family>.glb, metadata -> <family>.json
          render  night turntable lineup + an in-context shot (CPU Cycles, <= 1280 px) -> --out DIR
  tools/blender/run_guarded.sh blender -b -P tools/blender/rocks/rocks.py -- --stage tiles   (tileable surfaces)

Options: --only a,b (variants), --out DIR (renders), --size N (render width).
"""
import bpy
import bmesh
import json
import math
import os
import random
import sys
import time
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import rock_shapes as RS  # noqa: E402
from rock_families import FAMILIES  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
SRC = os.path.join(ROOT, "art", "blender", "rocks")
OUT = os.path.join(ROOT, "art", "models", "rocks")
TEX = os.path.join(ROOT, "art", "textures", "rocks")
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(k, d=""):
    return args[args.index(k) + 1] if k in args else d


FAMILY = arg("--family")
STAGE = arg("--stage", "build")
ONLY = [s for s in arg("--only").split(",") if s]
REV = 1


def log(*a):
    print("ROCKS", *a, flush=True)


def fresh_scene():
    bpy.ops.wm.read_homefile(use_empty=True)
    scn = bpy.context.scene
    try:
        scn.render.engine = "CYCLES"
    except TypeError as e:
        log("engine", e)
    scn.cycles.device = "CPU"
    return scn


def coll(name):
    c = bpy.data.collections.get(name)
    if c is None:
        c = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(c)
    return c


def select_only(objs, active=None):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or (objs[0] if objs else None)


# --- build ----------------------------------------------------------------------------------------------------------

def evaluated_copy(ob, name, c):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, depsgraph=dg)
    me.name = name
    o = bpy.data.objects.new(name, me)
    c.objects.link(o)
    return o


def decimate_to(ob, tris):
    n = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    if n <= tris:
        return n
    m = ob.modifiers.new("Dec", "DECIMATE")
    m.decimate_type = "COLLAPSE"
    m.ratio = tris / n
    m.use_collapse_triangulate = True
    RS.apply_mod(ob, m)
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def triangulate(ob):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()


def smooth_shade(ob):
    for p in ob.data.polygons:
        p.use_smooth = True


def tri_count(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def fib_dirs(n):
    out = []
    g = math.pi * (3 - math.sqrt(5))
    for i in range(n):
        z = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(max(1 - z * z, 0))
        out.append(Vector((math.cos(g * i) * r, math.sin(g * i) * r, z)))
    return out


def hull_object(src, name, c, ndirs=72):
    """Convex collision piece: the support points of the LOD2 along 72 directions, hulled (<= 72 points)."""
    vs = [v.co.copy() for v in src.data.vertices]
    pts = {}
    for d in fib_dirs(ndirs):
        best = max(vs, key=lambda p: p.dot(d))
        pts[tuple(round(x, 4) for x in best)] = best
    bm = bmesh.new()
    for p in pts.values():
        bm.verts.new(p)
    bmesh.ops.convex_hull(bm, input=bm.verts[:])
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    c.objects.link(o)
    return o


def lod_err(lo, hi_bvh, samples=1500):
    """Geometric error of a LOD against the surface it stands for: the 90th percentile distance of its vertices."""
    vs = lo.data.vertices
    step = max(len(vs) // samples, 1)
    ds = []
    for i in range(0, len(vs), step):
        hit = hi_bvh.find_nearest(vs[i].co)
        if hit[0] is not None:
            ds.append(hit[3])
    ds.sort()
    return ds[int(len(ds) * 0.9)] if ds else 0.0


def stage_build(fam):
    spec = FAMILIES[fam]
    scn = fresh_scene()
    ch, cl, cc = coll("High"), coll("Low"), coll("Hull")
    meta = {}
    t0 = time.time()
    for vn, (gen, kw, target, tags) in spec["variants"].items():
        seed = sum(ord(c) * (i + 1) for i, c in enumerate(fam + vn)) + REV * 7919
        t = time.time()
        low0 = None
        if gen == "boulder":
            hi = RS.gen_boulder("H_" + vn, ch, seed, **kw)
        elif gen == "stone":
            hi = RS.gen_stone("H_" + vn, ch, seed, **kw)
        elif gen == "slab":
            hi = RS.gen_slab("H_" + vn, ch, seed, **kw)
        elif gen == "cliff":
            hi = RS.gen_cliff("H_" + vn, ch, seed, **kw)
        elif gen == "chunk":
            hi = RS.gen_basalt_chunk("H_" + vn, ch, seed, **kw)
        elif gen == "cairn":
            hi = RS.gen_cairn("H_" + vn, ch, seed, **kw)
        elif gen == "columns":
            low0, hi = RS.gen_columns("H_" + vn, ch, seed, kw["radius"], kw["height"], kw.get("wall"))
            hi.name = "H_" + vn
        else:
            raise ValueError(gen)
        # centre the base in x/y (the low and the hull follow)
        xs = [v.co.x for v in hi.data.vertices]
        ys = [v.co.y for v in hi.data.vertices]
        off = Vector(((min(xs) + max(xs)) * -0.5, (min(ys) + max(ys)) * -0.5, 0.0))
        hi.data.transform(Matrix.Translation(off))
        if low0 is not None:
            low0.data.transform(Matrix.Translation(off))
            low0.name = "L0_" + vn
            for c_ in list(low0.users_collection):
                c_.objects.unlink(low0)
            cl.objects.link(low0)
            triangulate(low0)
            n0 = tri_count(low0)
        else:
            low0 = evaluated_copy(hi, "L0_" + vn, cl)
            nh = tri_count(low0)
            n0 = decimate_to(low0, target)
            log(vn, "high", nh, "tris -> LOD0", n0)
        smooth_shade(low0)
        low0.data.materials.clear()
        meta[vn] = {"gen": gen, "tags": tags, "seed": seed, "build_s": round(time.time() - t, 1)}
        log(vn, "built in", round(time.time() - t, 1), "s")
    # one atlas per family: unwrap every LOD0, even texel density across variants, pack together
    lows = [o for o in cl.objects if o.name.startswith("L0_")]
    select_only(lows, lows[0])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.0, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    l1r, l2r = spec["lod"]
    dg = bpy.context.evaluated_depsgraph_get()
    for vn in meta:
        l0 = bpy.data.objects["L0_" + vn]
        hi = bpy.data.objects["H_" + vn]
        lods = [l0]
        for k, r in ((1, l1r), (2, l2r)):
            o = l0.copy()
            o.data = l0.data.copy()
            o.name = "L%d_%s" % (k, vn)
            cl.objects.link(o)
            decimate_to(o, max(int(tri_count(l0) * r), 24))
            smooth_shade(o)
            lods.append(o)
        hull = hull_object(lods[2], "HULL_" + vn, cc)
        hb = BVHTree.FromObject(hi, dg)
        b0 = BVHTree.FromObject(l0, dg)
        e0 = lod_err(l0, hb)
        errs = [lod_err(lods[1], b0), lod_err(lods[2], b0)]
        vs = [v.co for v in l0.data.vertices]
        lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
        up = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
        meta[vn].update({
            # Godot axes: x = x, y = Blender z (height above ground), z = Blender -y
            "ext": [round(up.x - lo.x, 4), round(up.z, 4), round(up.y - lo.y, 4)],
            "centre": [round((up.x + lo.x) * 0.5, 4), round(-(up.y + lo.y) * 0.5, 4)],
            "sink": round(-lo.z, 4),
            "tris": [tri_count(x) for x in lods],
            "verts": [len(x.data.vertices) for x in lods],
            "bake_err": round(e0, 5),
            "lod_err": [round(e, 5) for e in errs],
            "hull_pts": len(hull.data.vertices),
        })
        log(vn, meta[vn])
    os.makedirs(SRC, exist_ok=True)
    with open(os.path.join(SRC, fam + "_build.json"), "w") as f:
        json.dump(meta, f, indent=1, sort_keys=True)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(SRC, fam + ".blend"), compress=True)
    log("build", fam, "done in", round(time.time() - t0, 1), "s")


# --- bake -------------------------------------------------------------------------------------------------------------

def N(nt, kind, **kw):
    n = nt.nodes.new(kind)
    for k, v in kw.items():
        if k.startswith("in_"):
            n.inputs[k[3:].replace("_", " ")].default_value = v
        else:
            setattr(n, k, v)
    return n


def L(nt, a, b):
    nt.links.new(a, b)


def math_node(nt, op, a, b=None, clamp=False):
    m = nt.nodes.new("ShaderNodeMath")
    m.operation = op
    m.use_clamp = clamp
    for i, x in enumerate((a, b)):
        if x is None:
            continue
        if isinstance(x, (int, float)):
            m.inputs[i].default_value = x
        else:
            nt.links.new(x, m.inputs[i])
    return m.outputs[0]


def maprange(nt, x, a, b, c=0.0, d=1.0, smooth=True):
    m = nt.nodes.new("ShaderNodeMapRange")
    m.interpolation_type = "SMOOTHSTEP" if smooth else "LINEAR"
    nt.links.new(x, m.inputs["Value"])
    m.inputs["From Min"].default_value = a
    m.inputs["From Max"].default_value = b
    m.inputs["To Min"].default_value = c
    m.inputs["To Max"].default_value = d
    return m.outputs["Result"]


def mask_material(scale):
    """Emission material on the highs: R cavity (pointiness), G moss macro mask, B lichen colonies."""
    m = bpy.data.materials.new("RK_masks")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = N(nt, "ShaderNodeOutputMaterial")
    em = N(nt, "ShaderNodeEmission")
    L(nt, em.outputs[0], out.inputs["Surface"])
    geo = N(nt, "ShaderNodeNewGeometry")
    tc = N(nt, "ShaderNodeTexCoord")
    cav = maprange(nt, geo.outputs["Pointiness"], 0.44, 0.56)
    sep = N(nt, "ShaderNodeSeparateXYZ")
    L(nt, geo.outputs["Normal"], sep.inputs[0])
    nz = N(nt, "ShaderNodeTexNoise", in_Scale=1.4 / scale, in_Detail=4.0, in_Roughness=0.6)
    L(nt, tc.outputs["Object"], nz.inputs["Vector"])
    up = math_node(nt, "ADD", sep.outputs["Z"], math_node(nt, "MULTIPLY", math_node(nt, "SUBTRACT", nz.outputs["Fac"], 0.5), 0.9))
    moss = maprange(nt, up, 0.38, 0.82)
    crev = math_node(nt, "MULTIPLY", maprange(nt, cav, 0.45, 0.15), maprange(nt, sep.outputs["Z"], -0.3, 0.3))
    moss = math_node(nt, "MAXIMUM", moss, math_node(nt, "MULTIPLY", crev, 0.6))
    # lichen: round colonies (voronoi F1 under a radius), patchy, on exposed faces and flanks
    wnz = N(nt, "ShaderNodeTexNoise", in_Scale=6.0 / scale, in_Detail=2.0)
    L(nt, tc.outputs["Object"], wnz.inputs["Vector"])
    vmix = N(nt, "ShaderNodeMix", data_type="VECTOR")
    vmix.inputs["Factor"].default_value = 0.08
    L(nt, tc.outputs["Object"], vmix.inputs[4])
    L(nt, wnz.outputs["Color"], vmix.inputs[5])
    vor = N(nt, "ShaderNodeTexVoronoi", feature="F1", in_Scale=16.0 / scale, in_Randomness=1.0)
    L(nt, vmix.outputs[1], vor.inputs["Vector"])
    spot = maprange(nt, vor.outputs["Distance"], 0.34, 0.16)
    patch = N(nt, "ShaderNodeTexNoise", in_Scale=0.9 / scale, in_Detail=2.0)
    L(nt, tc.outputs["Object"], patch.inputs["Vector"])
    lich = math_node(nt, "MULTIPLY", spot, maprange(nt, patch.outputs["Fac"], 0.5, 0.62))
    lich = math_node(nt, "MULTIPLY", lich, maprange(nt, cav, 0.35, 0.6))
    cc = N(nt, "ShaderNodeCombineColor")
    L(nt, cav, cc.inputs[0])
    L(nt, moss, cc.inputs[1])
    L(nt, lich, cc.inputs[2])
    L(nt, cc.outputs[0], em.inputs["Color"])
    return m


def tone_material(scale):
    """Emission on the highs: macro tone (1 neutral): strata bands, water-stain streaks running down from ledges."""
    m = bpy.data.materials.new("RK_tone")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = N(nt, "ShaderNodeOutputMaterial")
    em = N(nt, "ShaderNodeEmission")
    L(nt, em.outputs[0], out.inputs["Surface"])
    tc = N(nt, "ShaderNodeTexCoord")
    geo = N(nt, "ShaderNodeNewGeometry")
    sep = N(nt, "ShaderNodeSeparateXYZ")
    L(nt, geo.outputs["Normal"], sep.inputs[0])
    wave = N(nt, "ShaderNodeTexWave", wave_type="BANDS", bands_direction="Z", in_Scale=0.7 / scale, in_Distortion=4.0,
             in_Detail=3.0, in_Detail_Scale=1.2)
    L(nt, tc.outputs["Object"], wave.inputs["Vector"])
    band = maprange(nt, wave.outputs["Fac"], 0.0, 1.0, 0.8, 1.0)
    vm = N(nt, "ShaderNodeVectorMath", operation="MULTIPLY")
    vm.inputs[1].default_value = (9.0 / scale, 9.0 / scale, 0.35 / scale)
    L(nt, tc.outputs["Object"], vm.inputs[0])
    st = N(nt, "ShaderNodeTexNoise", in_Scale=1.0, in_Detail=3.0, in_Roughness=0.55)
    L(nt, vm.outputs[0], st.inputs["Vector"])
    side = maprange(nt, math_node(nt, "ABSOLUTE", sep.outputs["Z"]), 0.75, 0.3)
    streak = math_node(nt, "MULTIPLY", maprange(nt, st.outputs["Fac"], 0.5, 0.68, 0.0, 0.28), side)
    tone = math_node(nt, "MULTIPLY", band, math_node(nt, "SUBTRACT", 1.0, streak))
    L(nt, tone, em.inputs["Color"])
    return m


def bake_target(img):
    m = bpy.data.materials.new("BK_" + img.name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = N(nt, "ShaderNodeOutputMaterial")
    b = N(nt, "ShaderNodeBsdfPrincipled")
    L(nt, b.outputs[0], out.inputs[0])
    t = N(nt, "ShaderNodeTexImage")
    t.image = img
    nt.nodes.active = t
    t.select = True
    return m


def stage_bake(fam):
    spec = FAMILIES[fam]
    path = os.path.join(SRC, fam + ".blend")
    bpy.ops.wm.open_mainfile(filepath=path)
    scn = bpy.context.scene
    scn.render.engine = "CYCLES"
    scn.cycles.device = "CPU"
    scn.cycles.use_denoising = False
    scn.render.bake.margin = 6
    meta = json.load(open(os.path.join(SRC, fam + "_build.json")))
    size = spec["atlas"]
    names = list(meta.keys())
    # a ground plane for the contact AO (the buried foot darkens)
    gp = bpy.data.objects.get("BK_ground")
    if gp is None:
        me = bpy.data.meshes.new("BK_ground")
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=40.0)
        bm.to_mesh(me)
        bm.free()
        gp = bpy.data.objects.new("BK_ground", me)
        bpy.context.scene.collection.objects.link(gp)
    for o in bpy.data.objects:
        o.hide_render = True
        o.hide_set(False)
    scale = {"stones": 0.5, "boulders": 1.6, "slabs": 1.4, "cliffs": 5.0, "basalt": 2.0, "cairns": 0.9}[fam]
    mmask, mtone = mask_material(scale), tone_material(scale)
    imgs = {}
    for pas in ("normal", "ao", "mask", "tone"):
        im = bpy.data.images.new("%s_%s" % (fam, pas), size, size, alpha=False, float_buffer=False, is_data=True)
        imgs[pas] = im
    tmat = {p: bake_target(imgs[p]) for p in imgs}
    plain = bpy.data.materials.new("RK_plain")
    t0 = time.time()
    for i, vn in enumerate(names):
        hi = bpy.data.objects["H_" + vn]
        lo = bpy.data.objects["L0_" + vn]
        err = float(meta[vn]["bake_err"])
        ext = max(meta[vn]["ext"])
        cage = min(max(err * 3.0, ext * 0.004, 0.01), ext * 0.05)
        ray = cage * 2.2
        hi.hide_render = False
        lo.hide_render = False
        for pas, kw, samples in (("normal", dict(type="NORMAL", normal_space="TANGENT"), 1),
                                 ("ao", dict(type="AO"), 24),
                                 ("mask", dict(type="EMIT"), 1),
                                 ("tone", dict(type="EMIT"), 1)):
            gp.hide_render = pas != "ao"
            hi.data.materials.clear()
            hi.data.materials.append(mmask if pas == "mask" else (mtone if pas == "tone" else plain))
            lo.data.materials.clear()
            lo.data.materials.append(tmat[pas])
            scn.cycles.samples = samples
            select_only([hi, lo], lo)
            bpy.ops.object.bake(use_selected_to_active=True, cage_extrusion=cage, max_ray_distance=ray, margin=6,
                                use_clear=(i == 0), **kw)
        hi.hide_render = True
        lo.hide_render = True
        lo.data.materials.clear()
        hi.data.materials.clear()
        log("baked", vn, "cage", round(cage, 3), "in", round(time.time() - t0, 1), "s")
    px = {}
    for p, im in imgs.items():
        a = np.empty(size * size * 4, np.float32)
        im.pixels.foreach_get(a)
        px[p] = a.reshape(size, size, 4)
    # coverage: texels no island reached keep the clear colour; the margin already dilated them 6 px
    n = np.zeros((size, size, 4), np.float32)
    n[..., 0:2] = px["normal"][..., 0:2]
    n[..., 2] = px["tone"][..., 0]
    n[..., 3] = 1.0
    m = np.zeros((size, size, 4), np.float32)
    m[..., 0] = px["ao"][..., 0]
    m[..., 1] = px["mask"][..., 0]
    m[..., 2] = px["mask"][..., 1]
    m[..., 3] = px["mask"][..., 2]
    os.makedirs(OUT, exist_ok=True)
    for stem, arr, alpha in (("_n", n, False), ("_m", m, True)):
        im = bpy.data.images.new(fam + stem, size, size, alpha=alpha, is_data=True)
        im.alpha_mode = "CHANNEL_PACKED"
        im.pixels.foreach_set(arr.ravel())
        im.filepath_raw = os.path.join(OUT, fam + stem + ".png")
        im.file_format = "PNG"
        scn.render.image_settings.color_mode = "RGBA" if alpha else "RGB"
        im.save()
        log("wrote", im.filepath_raw)
    # keep the bake images out of the .blend (the PNGs are the result)
    log("bake", fam, "done in", round(time.time() - t0, 1), "s")


# --- export -----------------------------------------------------------------------------------------------------------

def stage_export(fam):
    path = os.path.join(SRC, fam + ".blend")
    bpy.ops.wm.open_mainfile(filepath=path)
    meta = json.load(open(os.path.join(SRC, fam + "_build.json")))
    objs = []
    for vn in meta:
        for nm in ("L0_", "L1_", "L2_", "HULL_"):
            o = bpy.data.objects[nm + vn]
            o.data.materials.clear()
            o.location = (0, 0, 0)
            objs.append(o)
    # the glTF node names are the game's lookup keys: <variant>_LOD0/1/2 and <variant>_hull
    rename = {}
    for o in objs:
        pre, vn = o.name.split("_", 1)
        new = vn + ("_hull" if pre == "HULL" else "_LOD" + pre[1])
        rename[o] = o.name
        o.name = new
        o.data.name = new
    for o in bpy.context.view_layer.objects:
        o.hide_set(False)
    select_only(objs, objs[0])
    os.makedirs(OUT, exist_ok=True)
    glb = os.path.join(OUT, fam + ".glb")
    bpy.ops.export_scene.gltf(filepath=glb, export_format="GLB", use_selection=True, export_apply=False, export_yup=True,
                              export_tangents=True, export_materials="NONE", export_vertex_color="NONE",
                              export_animations=False, export_skins=False, export_morph=False, export_extras=False)
    spec = FAMILIES[fam]
    out = {"family": fam, "rev": REV, "atlas": spec["atlas"], "variants": {}}
    for vn, d in meta.items():
        out["variants"][vn] = {k: d[k] for k in ("ext", "centre", "sink", "tris", "lod_err", "tags", "hull_pts")}
    with open(os.path.join(OUT, fam + ".json"), "w") as f:
        json.dump(out, f, indent=1, sort_keys=True)
    log("exported", glb, os.path.getsize(glb) // 1024, "KB", len(meta), "variants")


if __name__ == "__main__":
    t = time.time()
    if STAGE == "build":
        stage_build(FAMILY)
    elif STAGE == "bake":
        stage_bake(FAMILY)
    elif STAGE == "export":
        stage_export(FAMILY)
    elif STAGE == "render":
        import rock_look
        rock_look.stage_render(FAMILY, arg("--out"), int(arg("--size", "1280")), ONLY)
    elif STAGE == "tiles":
        import rock_tiles
        rock_tiles.stage_tiles(TEX, ONLY, arg("--scans"))
    else:
        raise SystemExit("unknown stage " + STAGE)
    log("stage", STAGE, FAMILY, "finished in", round(time.time() - t, 1), "s")
