"""Reduce existing GLBs in place: import, reduce_lib.reduce_scene, export. One Blender process for a whole family.

  tools/blender/run_guarded.sh blender -b -P tools/blender/reduce_glb.py -- [--factor 10] [--floor 24] [--planar]
        [--no-normals] [--out DIR] art/models/rocks/*.glb

The geometry is exported by Blender to a scratch GLB and spliced into the original file (glb_splice.py), so skeletons, clips,
materials and extras are never round-tripped. Idempotent: the first run records each mesh's triangle count in tools/blender/reduce_baseline.json and every run aims at
baseline / factor. Skeletons, skins, animation clips, node names, extras, materials and vertex colours are written back the
way they came (tools/blender/reduce_check.py compares a before and after pair).
"""
import os
import sys
import time

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glb_splice  # noqa: E402
import reduce_lib  # noqa: E402

SCRATCH = os.environ.get("TMPDIR", "/tmp")
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))


def parse():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = dict(factor=10.0, floor=40, planar=False, normals=True, out=None, files=[], overrides={})
    i = 0
    while i < len(a):
        t = a[i]
        if t == "--factor":
            o["factor"] = float(a[i + 1]); i += 1
        elif t == "--floor":
            o["floor"] = int(a[i + 1]); i += 1
        elif t == "--planar":
            o["planar"] = True
        elif t == "--no-normals":
            o["normals"] = False
        elif t == "--override":          # --override G_BodyHead=3 : meshes whose name contains it use that factor
            k, v = a[i + 1].split("="); o["overrides"][k] = float(v); i += 1
        elif t == "--out":
            o["out"] = a[i + 1]; i += 1
        else:
            o["files"].append(t)
        i += 1
    return o


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for blk in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.armatures, bpy.data.actions):
        for x in list(blk):
            blk.remove(x)


def do_file(path, opt, baseline):
    rel = os.path.relpath(path, os.path.join(ROOT, "art", "models"))
    reset()
    bpy.ops.import_scene.gltf(filepath=path, import_shading='NORMALS', bone_heuristic='TEMPERANCE', disable_bone_shape=True,
                              guess_original_bind_pose=False, import_scene_extras=True, merge_vertices=True)
    has_anim = len(bpy.data.actions) > 0
    skinned = any(o.type == 'ARMATURE' for o in bpy.context.scene.objects)
    if not skinned:                  # static models are never cut (1 Dec, docs/model_audit_2026-12-01.md: the collapse wrecked hard surface)
        print("KEPT static", rel)
        return rel, 0, 0
    b, a, changed = reduce_lib.reduce_scene(opt["factor"], opt["floor"], opt["planar"] and not skinned, opt["normals"], baseline, rel, overrides=opt["overrides"])
    dst = os.path.join(opt["out"], rel) if opt["out"] else path
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if not changed:
        print("UNCHANGED", rel, b)
        return rel, b, b
    tmp = os.path.join(SCRATCH, "reduce_tmp.glb")
    kw = dict(filepath=tmp, export_format='GLB', export_apply=True, export_yup=True, export_materials='EXPORT',
              export_normals=True, export_texcoords=True, export_tangents=True, export_cameras=False, export_lights=False,
              export_extras=True, export_skins=True, export_animations=False, export_all_vertex_colors=True,
              export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True, export_image_format='AUTO')
    try:
        bpy.ops.export_scene.gltf(**kw)
    except TypeError:
        for k in ("export_all_vertex_colors", "export_active_vertex_color_when_no_material"):
            kw.pop(k, None)
        bpy.ops.export_scene.gltf(**kw)
    old = open(path, "rb").read()
    new = open(tmp, "rb").read()
    out, report = glb_splice.splice(old, new, only=set(changed))
    with open(dst, "wb") as f:
        f.write(out)
    for r in report:
        print("  SPLICE", rel, r)
    print("REDUCED", rel, b, "->", a)
    return rel, b, a


def main():
    opt = parse()
    baseline = reduce_lib.load_baseline()
    t0 = time.time()
    tot_b = tot_a = 0
    for f in opt["files"]:
        rb, ra = 0, 0
        try:
            _, rb, ra = do_file(os.path.abspath(f), opt, baseline)
        except Exception as e:  # keep going: one bad file does not stop a family
            import traceback
            traceback.print_exc()
            print("FAILED", f, e)
        tot_b += rb
        tot_a += ra
        if opt["out"] is None:
            reduce_lib.save_baseline(baseline)
    print("FAMILY TOTAL", tot_b, "->", tot_a, "in", int(time.time() - t0), "s")


main()
