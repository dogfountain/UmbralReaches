"""Repair LOD chains that grow with distance in existing GLBs, in place (30 Nov, the assets audit, ART-3): every `<base>_LODn`
mesh with as many triangles as its LOD(n-1) or more is rebuilt from LOD(n-1) (reduce_lib.lod_chains: a collapse to half,
normals projected) and spliced into the ORIGINAL file (glb_splice.py), so nothing else in the file changes.

  UMBRAL_REDUCE=0 tools/blender/run.sh lod_chain.py -- art/models/props_w2/chain_span.glb ...
  (UMBRAL_REDUCE=0: the export hook would cut the rebuilt LODs 10x again before the splice)

tools/blender/reduce_check.py OLD NEW then reports no LOD-order PROBLEM. Skinned files are left alone (the wanderer and the
shade are not this tool's: umbral-donts).
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glb_splice  # noqa: E402
import reduce_lib  # noqa: E402

SCRATCH = os.environ.get("TMPDIR", "/tmp")


def do_file(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path, import_shading='NORMALS', merge_vertices=True)
    objs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    if any(o.find_armature() for o in objs):
        print("SKIPPED (skinned)", path)
        return
    fixed = reduce_lib.lod_chains(objs)
    if not fixed:
        print("UNCHANGED", path)
        return
    tmp = os.path.join(SCRATCH, "lod_chain_tmp.glb")
    if os.environ.get("UMBRAL_REDUCE", "10") != "0":
        raise RuntimeError("run with UMBRAL_REDUCE=0 (the export hook would reduce the rebuilt LODs again)")
    real = bpy.ops.export_scene
    kw = dict(filepath=tmp, export_format='GLB', export_apply=True, export_yup=True, export_materials='EXPORT',
              export_normals=True, export_texcoords=True, export_tangents=True, export_cameras=False, export_lights=False,
              export_extras=True, export_animations=False, export_vertex_color='ACTIVE')
    try:
        real.gltf(**kw)
    except TypeError:
        kw.pop("export_vertex_color", None)
        real.gltf(**kw)
    old = open(path, "rb").read()
    out, report = glb_splice.splice(old, open(tmp, "rb").read(), only=set(fixed))
    with open(path, "wb") as f:
        f.write(out)
    for r in report:
        print("  SPLICE", os.path.basename(path), r)
    print("FIXED", path, fixed)


for f in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []):
    try:
        do_file(os.path.abspath(f))
    except Exception as e:  # keep going
        import traceback
        traceback.print_exc()
        print("FAILED", f, e)
