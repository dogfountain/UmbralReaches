"""Godot import settings of the Poly Haven sets (14 Dec: ph_props.py, ph_flora.py). Run after the pictures are in place, before or
after an import has seen them, then import:
    python3 tools/blender/polyhaven/import_settings.py && godot --headless --path . --import --quit
  pictures  VRAM compressed, mipmaps on, no 3D / roughness auto-detection (that rewrites the file from the editor):
              albedo  BPTC (high quality: a dark albedo's gradients band in DXT1)
              normal  flagged a normal map (two channels, RGTC)
              orm     DXT1 (soft data, half the memory)
  GLBs      barrel.glb, barrel_tipped.glb: tools/prop_lod_fold.gd folds their hand-made far LOD into the drawn mesh
            ground_stump.glb, ground_log.glb: the importer's LODs (a far MultiMesh of them draws a fraction of their triangles)
A picture with no .import yet gets one written whole (Godot fills in the uid and the paths at the import).
"""
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
PROPS = ["easybarrel", "easybucket", "easytub", "easychest", "easystool", "easycupboard", "easywheel", "easyfirepit", "easybranches",
         "easystones"]
FLORA = ["scan_stump_a", "scan_stump_b", "scan_log"]
BASE = {"compress/mode": "2", "compress/lossy_quality": "0.7", "compress/uastc_level": "0", "compress/rdo_quality_loss": "0.0",
        "compress/hdr_compression": "1", "compress/channel_pack": "0", "mipmaps/generate": "true", "mipmaps/limit": "-1",
        "roughness/mode": "1", "roughness/src_normal": '""', "process/channel_remap/red": "0", "process/channel_remap/green": "1",
        "process/channel_remap/blue": "2", "process/channel_remap/alpha": "3", "process/fix_alpha_border": "true",
        "process/premult_alpha": "false", "process/normal_map_invert_y": "false", "process/hdr_as_srgb": "false",
        "process/hdr_clamp_exposure": "false", "process/size_limit": "0", "detect_3d/compress_to": "0"}
KIND = {"albedo": {"compress/high_quality": "true", "compress/normal_map": "2"},
        "normal": {"compress/high_quality": "false", "compress/normal_map": "1"},
        "orm": {"compress/high_quality": "false", "compress/normal_map": "2"}}
ORDER = ["compress/mode", "compress/high_quality", "compress/lossy_quality", "compress/uastc_level", "compress/rdo_quality_loss",
         "compress/hdr_compression", "compress/normal_map", "compress/channel_pack", "mipmaps/generate", "mipmaps/limit",
         "roughness/mode", "roughness/src_normal", "process/channel_remap/red", "process/channel_remap/green",
         "process/channel_remap/blue", "process/channel_remap/alpha", "process/fix_alpha_border", "process/premult_alpha",
         "process/normal_map_invert_y", "process/hdr_as_srgb", "process/hdr_clamp_exposure", "process/size_limit",
         "detect_3d/compress_to"]
GLB = {"art/models/props/barrel.glb": {"import_script/path": '"res://tools/prop_lod_fold.gd"'},
       "art/models/props/barrel_tipped.glb": {"import_script/path": '"res://tools/prop_lod_fold.gd"'},
       "art/models/flora/ground_stump.glb": {"meshes/generate_lods": "true"},
       "art/models/flora/ground_log.glb": {"meshes/generate_lods": "true"}}


def patch(path, kv):
    s = open(path).read()
    t = s
    for k, v in kv.items():
        t, n = re.subn(r"^%s=.*$" % re.escape(k), lambda m: "%s=%s" % (k, v), t, flags=re.M)
        if n == 0:
            print("no %s in %s" % (k, path))
    if t != s:
        tmp = path + ".tmp"
        open(tmp, "w").write(t)
        os.replace(tmp, path)
        return 1
    return 0


def picture(rel, kind):
    path = os.path.join(ROOT, rel)
    if not os.path.exists(path):
        print("missing", rel)
        return 0
    kv = dict(BASE, **KIND[kind])
    imp = path + ".import"
    if os.path.exists(imp):
        return patch(imp, kv)
    body = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://%s"\n\n[params]\n\n' % rel
    body += "".join("%s=%s\n" % (k, kv[k]) for k in ORDER)
    open(imp, "w").write(body)
    return 1


n = 0
for folder, names in (("art/textures/props_w2", PROPS), ("art/textures/flora", FLORA)):
    for name in names:
        for kind in ("albedo", "normal", "orm"):
            n += picture("%s/%s_%s.png" % (folder, name, kind), kind)
for rel, kv in GLB.items():
    imp = os.path.join(ROOT, rel + ".import")
    if os.path.exists(imp):
        n += patch(imp, kv)
    else:
        print("no import file yet for", rel)
print("import settings written or changed in", n, "files")
