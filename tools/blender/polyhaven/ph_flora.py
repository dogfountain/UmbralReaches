"""The forest floor's stumps and fallen logs from Poly Haven scans (CC0), 14 Dec: art/models/flora/ground_stump.glb and
ground_log.glb, three variants each as before (FloraAssets._ground reads `<kind>_<v>_bark` and `<kind>_<v>_META`).

The route to the scan's own surface, the simplest there is: the mesh keeps the scan's UVs and wears a material of its own name
(scan_stump_a, scan_stump_b, scan_log: art/materials/flora/<name>.tres) on the flora's bark shader as it stands
(flora_bark.gdshader), pointed at the baked scan pictures in art/textures/flora/. No shader was touched. The mesh carries what
that shader reads: UV2 = (0, 0) (dead wood does not sway), CUSTOM0 = (AO 1, moss 0, level 0): the scan brings its own moss and the
baked ORM its own occlusion (red), roughness (green) and cavity (blue, from the scan's AO: where rain soaks first).

  tools/blender/run_guarded.sh "/Applications/Blender 5.app/Contents/MacOS/Blender" -b --factory-startup \
      -P tools/blender/polyhaven/ph_flora.py -- [--only stump,log] [--stage build|grade|all] [--src DIR] [--raw DIR]
      [--flora-out DIR] [--texflora-out DIR]
Sources: tree_stump_01, tree_stump_02, dead_tree_trunk_02 (https://polyhaven.com/a/<id>; authors in assets/provenance.csv).
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector as V

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import ph_lib as P  # noqa: E402

OUT = os.path.expanduser(P.arg("--flora-out", os.path.join(P.ROOT, "art", "models", "flora")))
TEX = os.path.expanduser(P.arg("--texflora-out", os.path.join(P.ROOT, "art", "textures", "flora")))
STAGE = P.arg("--stage", "all")
ONLY = [s for s in (P.arg("--only", "") or "").split(",") if s]

GRADE = {
    # (second pass, 14 Dec: at x0.5 the scans stood at bark_oak's 0.05 and were lost in the wood at night; the dead wood they
    # replace was bark_dead x 0.82 = 0.13, and x0.8 with a little more colour out sets them between the two.
    # Third pass: k multiplies the RAW bake (luminance 0.09-0.105), so x0.8 was 0.07-0.08, and the night's light is blue: a brown
    # scan with its blue at a third of its red drew well under the grey dead bark it replaced. Half its colour out and the
    # luminance up to bark_dead's 0.11-0.12 brings the blue to about 0.085.
    # Fourth pass (15 Dec): that drew them as grey stone, "washed ghosts, not wood". The colour is back and warmed a step
    # past the scan's own (red up, blue down: what the blue light takes, the tint gives), at a luminance of 0.095, between
    # bark_oak's 0.045 and bark_dead's 0.13: brown wood that still stands out of the dark. The stumps at full colour drew
    # orange where a light reached them (65/43/39 beside ground at 38/37/33), so theirs is x0.85: r37_timber's own ratios)
    "scan_stump_a": dict(k=1.0, sat=0.85, tint=(1.12, 1.0, 0.8), shrink=0, blue="cavity"),
    "scan_stump_b": dict(k=1.0, sat=0.85, tint=(1.12, 1.0, 0.8), shrink=0, blue="cavity"),
    "scan_log": dict(k=0.9, sat=0.95, tint=(1.05, 1.0, 0.9), shrink=0, blue="cavity"),
}


def channels(o, mat_name):
    """The flora bark shader's vertex channels on a scan mesh, and the material name the game maps to its .tres."""
    me = o.data
    me.uv_layers[0].name = "UVMap"
    for nm in ("UV2", "C0a", "C0b"):
        if nm not in me.uv_layers:
            me.uv_layers.new(name=nm, do_init=False)
    n = len(me.loops)
    # (the export writes v as 1 - v) UV2 = (sway 0, phase 0); C0a = (AO 1, moss 0); C0b = (level 0, 0)
    for nm, uv in (("UV2", (0.0, 1.0)), ("C0a", (1.0, 1.0)), ("C0b", (0.0, 1.0))):
        me.uv_layers[nm].data.foreach_set("uv", np.tile(np.array(uv, dtype=np.float32), n))
    me.uv_layers.active = me.uv_layers["UVMap"]
    P.white(o)
    m = bpy.data.materials.get(mat_name) or bpy.data.materials.new(mat_name)
    m.use_backface_culling = True
    me.materials.clear()
    me.materials.append(m)


def meta(name, spread, h, r):
    e = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(e)
    e.scale = (spread, r, h)                                   # the game reads (spread, h, collision radius): Blender y is its -z
    return e


def export(objs, file):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, file)
    P.only(objs, objs[0])
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True,
                              export_texcoords=True, export_normals=True, export_tangents=False, export_materials="EXPORT",
                              export_image_format="NONE", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_attributes=False, export_extras=False, export_cameras=False, export_lights=False,
                              export_animations=False, export_skins=False, export_morph=False)
    P.log("exported", path, os.path.getsize(path) // 1024, "KB", {o.name: P.tris(o) for o in objs if o.type == 'MESH'})


def rim_down(o, z):
    """The open rim's verts carried down to `z`: the scan's cut edge goes deep under the turf (a stump on a slope shows none)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for e in bm.edges:
        if len(e.link_faces) == 1:
            for v in e.verts:
                v.co.z = min(v.co.z, z)
    bm.to_mesh(o.data)
    bm.free()
    o.data.update()


def game_box(o):
    lo, hi = P.bbox([o])
    return [round(x, 3) for x in (lo.x, lo.z, -hi.y, hi.x - lo.x, hi.z - lo.z, hi.y - lo.y)]


# --- stumps ----------------------------------------------------------------------------------------------------------
# (scan, bake name, the scan's own ground line: its soil skirt below that is buried)
STUMP_SRC = {"a": ("tree_stump_01", "scan_stump_a", -0.03), "b": ("tree_stump_02", "scan_stump_b", -0.04)}
# variant -> (source, scale in plan, scale in height, yaw degrees, mirrored): about the old stumps' size (0.6-0.96 tall, 1 m through).
# (second pass, 14 Dec: the scans are cut low, 0.33-0.41 m, and at one scale they stood 0.49-0.58 where the old ones stood
# 0.6-0.96: each is drawn up in height by a quarter to a third more than in plan, which bark's upright furrows do not show)
STUMPS = [("a", 1.4, 1.75, 0.0, False), ("b", 1.5, 2.0, 0.0, False), ("b", 1.3, 1.75, 115.0, True)]


def stump():
    P.reset()
    lows = {}
    for key, (asset, name, ground) in STUMP_SRC.items():
        his = P.load(asset)
        lo = P.decimate(P.join([P.dup(h) for h in his], "low_" + key), 1500, sharp=180.0)
        # the trunk's middle (its top third's verts) on the origin, the scan's ground line at z = 0
        top = max(v.co.z for v in lo.data.vertices)
        up = [v.co for v in lo.data.vertices if v.co.z > ground + (top - ground) * 0.66]
        c = sum(up, V()) / len(up)
        P.xform(his + [lo], Matrix.Translation((-c.x, -c.y, -ground)))
        P.bake(lo, his, name, 2048, cage=0.01, ground=None)
        h = top - ground
        r = float(np.percentile([math.hypot(v.co.x, v.co.y) for v in lo.data.vertices if v.co.z > h * 0.5], 90))
        lows[key] = (lo, h, r)
        for o in his:
            bpy.data.objects.remove(o, do_unlink=True)
        P.log("stump", key, "height", round(h, 3), "trunk radius", round(r, 3), "open edges", P.open_edges(lo))
    objs = []
    for i, (key, sp, sh, yaw, mirror) in enumerate(STUMPS):
        src, h, r = lows[key]
        o = P.dup(src, "stump_%d_bark" % i)
        m = Matrix.Rotation(math.radians(yaw), 4, 'Z') @ Matrix.Diagonal((-sp if mirror else sp, sp, sh, 1.0))
        P.xform([o], m)
        if mirror:
            o.data.flip_normals()
        rim_down(o, -0.5)
        P.shade(o, 180.0)
        channels(o, STUMP_SRC[key][1])
        lo, hi = P.bbox([o])
        spread = max(hi.x - lo.x, hi.y - lo.y) * 0.5
        objs += [o, meta("stump_%d_META" % i, spread, h * sh, r * sp)]
        P.log("stump_%d" % i, "tris", P.tris(o), "h", round(h * sh, 3), "r", round(r * sp, 3), "box (game)", game_box(o))
    export(objs, "ground_stump.glb")


# --- fallen logs -----------------------------------------------------------------------------------------------------
# variant -> (scale, roll degrees about the trunk, end for end): 6.1, 4.9 and 5.5 m long as the old three
LOGS = [(1.5, 0.0, False), (1.2, 172.0, True), (1.36, 78.0, False)]


def _level(objs):
    """The trunk's line (a fit through its slices' middles) laid along x through the origin."""
    lo = objs[-1]
    co = np.array([v.co[:] for v in lo.data.vertices], dtype=np.float64)
    xs = np.linspace(co[:, 0].min(), co[:, 0].max(), 25)
    mids = []
    for a, b in zip(xs[:-1], xs[1:]):
        s = co[(co[:, 0] >= a) & (co[:, 0] < b)]
        if len(s) > 8:
            mids.append(np.median(s, axis=0))
    mids = np.array(mids)
    c = mids.mean(axis=0)
    _, _, vt = np.linalg.svd(mids - c)
    d = V(vt[0]) if vt[0][0] > 0 else -V(vt[0])
    q = d.rotation_difference(V((1, 0, 0))).to_matrix().to_4x4()
    P.xform(objs, q @ Matrix.Translation(-V(c)))


def _radius(o):
    """The trunk's radius: the median over its slices of the half width across (the stubs are few slices)."""
    co = np.array([v.co[:] for v in o.data.vertices], dtype=np.float64)
    xs = np.linspace(co[:, 0].min(), co[:, 0].max(), 25)
    rs = []
    for a, b in zip(xs[:-1], xs[1:]):
        s = co[(co[:, 0] >= a) & (co[:, 0] < b)]
        if len(s) > 8:
            rs.append(float(np.percentile(np.hypot(s[:, 1], s[:, 2]), 60)))
    return float(np.median(rs))


def log():
    P.reset()
    his = P.load("dead_tree_trunk_02")
    lo = P.decimate(P.join([P.dup(h) for h in his], "low_log"), 3000, sharp=180.0)
    _level(his + [lo])
    P.bake(lo, his, "scan_log", 2048, cage=0.012, ground=None)
    r = _radius(lo)
    P.log("log radius", round(r, 3), "open edges", P.open_edges(lo))
    objs = []
    for i, (s, roll, flip) in enumerate(LOGS):
        o = P.dup(lo, "log_%d_bark" % i)
        m = Matrix.Diagonal((s, s, s, 1.0)) @ Matrix.Rotation(math.radians(roll), 4, 'X')
        if flip:
            m = Matrix.Rotation(math.pi, 4, 'Z') @ m
        P.xform([o], m)
        # the trunk lies 6 cm in the turf along most of its length (what hangs lower, a stub, is in the ground)
        co = np.array([v.co[:] for v in o.data.vertices], dtype=np.float64)
        xs = np.linspace(co[:, 0].min(), co[:, 0].max(), 25)
        lows = [np.percentile(co[(co[:, 0] >= a) & (co[:, 0] < b)][:, 2], 3) for a, b in zip(xs[:-1], xs[1:])
                if ((co[:, 0] >= a) & (co[:, 0] < b)).sum() > 8]
        z0 = float(np.percentile(lows, 35))
        P.xform([o], Matrix.Translation((-(co[:, 0].min() + co[:, 0].max()) * 0.5, 0.0, -z0 - 0.06 * s)))
        P.shade(o, 180.0)
        channels(o, "scan_log")
        blo, bhi = P.bbox([o])
        objs += [o, meta("log_%d_META" % i, (bhi.x - blo.x) * 0.5, r * s * 1.1, r * s)]
        P.log("log_%d" % i, "tris", P.tris(o), "r", round(r * s, 3), "box (game)", game_box(o))
    export(objs, "ground_log.glb")


RECIPES = {"stump": (stump, ["scan_stump_a", "scan_stump_b"]), "log": (log, ["scan_log"])}

if __name__ == "__main__":
    for name in (ONLY or list(RECIPES)):
        fn, sets = RECIPES[name]
        if STAGE in ("build", "all"):
            try:
                fn()
            except Exception:                                   # (the other recipes still run; the log names this one)
                import traceback
                traceback.print_exc()
                P.log("FAILED", name)
                continue
        if STAGE in ("grade", "all") and not P.DRY:
            if STAGE == "grade":
                P.reset()
            for s in sets:
                P.grade(s, out_dir=TEX, **GRADE[s])
        P.log("done", name, STAGE)
