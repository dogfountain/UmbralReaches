"""The rock library's Godot import settings (run after an import has written the .import files, then import again):
  atlases and tiles: VRAM compressed, high quality (BPTC: the packed normal channels stay clean; DXT1 blocks them), except the
  soft RGB masks (<family>_m: AO, cavity, moss), which take DXT1 at half the memory,
  mipmaps, no normal-map auto-detection (the shader unpacks RG itself), no 3D detection;
  GLBs: no importer LODs and no shadow meshes (the library authors its own LOD0/1/2; rock_kit.gd builds the meshes).
    python3 tools/blender/rocks/import_settings.py"""
import glob
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
TEX = {"compress/mode": "2", "compress/high_quality": "true", "compress/normal_map": "2", "mipmaps/generate": "true",
       "detect_3d/compress_to": "0"}
GLB = {"meshes/generate_lods": "false", "meshes/create_shadow_meshes": "false", "meshes/ensure_tangents": "true"}


def patch(path, kv):
    s = open(path).read()
    t = s
    for k, v in kv.items():
        t = re.sub(r"^%s=.*$" % re.escape(k), "%s=%s" % (k, v), t, flags=re.M)
    if t != s:
        open(path, "w").write(t)
        return 1
    return 0


# the masks (AO, cavity, moss: soft, RGB) take DXT1: 4 bits a texel, half of BPTC's 8
MASK = dict(TEX, **{"compress/high_quality": "false"})
n = 0
for p in glob.glob(os.path.join(ROOT, "art/models/rocks/*.png.import")) + glob.glob(os.path.join(ROOT, "art/textures/rocks/*.png.import")):
    n += patch(p, MASK if p.endswith("_m.png.import") else TEX)
for p in glob.glob(os.path.join(ROOT, "art/models/rocks/*.glb.import")):
    n += patch(p, GLB)
print("import settings changed in", n, "files")
