"""The wave-2 tiling sets from CC0 photoscans (ambientCG, CC0 1.0; downloaded by the lead under Luke's approval, 25 Nov). The
photoscans are read as bake SOURCES only and never committed: each is resampled to 1024, its albedo graded into the game's
palette (its mean value matched to the hand-made r37 set it replaces, so the night's exposure holds, then a per-set tint:
silvered oak, warm lime, blue-grey slate, honey-grey ashlar, black iron), its AO / roughness / metal packed as ORM, and written to
art/textures/props_w2/w2set_<set>_{albedo,normal,orm}.png. core/world/props_w2/w2_models.gd and w2_lib.preview_materials prefer
these over the r37 sets for w2s_/w2c_ materials (the models keep their UVs: nothing is re-exported).

  tools/blender/run_guarded.sh blender -b -P tools/blender/props_w2/w2_sets.py -- --src <folder of the CC0 sets>
"""
import bpy
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
import w2_lib as L

SRC = L.arg("--src", "")
N = 1024
# set -> (source set, tint (multiplied after the value match), roughness bias, metal (None: the source's map or 0))
SETS = {
    "timber": ("Planks037A", (0.92, 0.86, 0.8), 0.0, 0.0),
    "daub": ("Plaster001", (1.0, 0.95, 0.86), 0.05, 0.0),
    "slate": ("Rock064", (0.78, 0.84, 0.98), -0.05, 0.0),
    "ashlar": ("PavingStones138", (1.0, 0.94, 0.84), 0.0, 0.0),
    "hewn": ("Rock063", (0.96, 0.95, 0.94), 0.0, 0.0),
    "stone": ("Rock058", (0.92, 0.94, 0.96), 0.0, 0.0),
    "iron": ("Metal055A", (0.9, 0.88, 0.86), 0.05, None),
    "cloth": ("Fabric083", (0.95, 0.88, 0.78), 0.0, 0.0),
}


def find(folder, kind):
    for f in sorted(os.listdir(folder)):
        if f.endswith(".jpg") and ("_" + kind + ".") in f:
            return os.path.join(folder, f)
    return None


def load(path, colour=True):
    im = bpy.data.images.load(path)
    if not colour:
        im.colorspace_settings.name = 'Non-Color'
    im.scale(N, N)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(N, N, 4)
    bpy.data.images.remove(im)
    return a


def save(arr, path, colour=True):
    im = bpy.data.images.new(os.path.basename(path), N, N, alpha=False)
    if not colour:
        im.colorspace_settings.name = 'Non-Color'
    out = np.ones((N, N, 4), dtype=np.float32)
    out[..., :3] = np.clip(arr[..., :3], 0.0, 1.0)
    im.pixels[:] = out.ravel()
    im.filepath_raw = path
    im.file_format = 'PNG'
    im.save()
    bpy.data.images.remove(im)


def lum(a):
    return float((a[..., 0] * 0.2126 + a[..., 1] * 0.7152 + a[..., 2] * 0.0722).mean())


def main():
    os.makedirs(L.TEX, exist_ok=True)
    for name, (src, tint, rbias, metal) in SETS.items():
        folder = os.path.join(SRC, src)
        if not os.path.isdir(folder):
            print("SETS missing", src)
            continue
        col = load(find(folder, "Color"))
        nrm = load(find(folder, "NormalGL"), False)
        rough = load(find(folder, "Roughness"), False)[..., 0]
        aop = find(folder, "AmbientOcclusion")
        ao = load(aop, False)[..., 0] if aop else np.ones((N, N), dtype=np.float32)
        mp = find(folder, "Metalness")
        met = load(mp, False)[..., 0] if (mp and metal is None) else np.full((N, N), metal or 0.0, dtype=np.float32)
        # the value of the r37 set it replaces (the night was graded against those), then the tint
        ref = os.path.join(L.R37, "r37_%s_albedo.png" % name)
        target = 0.32
        if os.path.exists(ref):
            target = lum(load(ref))
        alb = col[..., :3] * (target / max(lum(col), 1e-4))
        grey = (alb[..., 0:1] * 0.2126 + alb[..., 1:2] * 0.7152 + alb[..., 2:3] * 0.0722)
        alb = grey + (alb - grey) * 0.85                     # a little less saturated than the scan: the tone and the tint carry the colour
        alb = alb * np.array(tint, dtype=np.float32)
        orm = np.stack([ao, np.clip(rough + rbias, 0.05, 1.0), met], -1)
        nrm3 = nrm[..., :3]                                   # (ambientCG maps tile as they are)
        base = os.path.join(L.TEX, "w2set_%s_" % name)
        save(alb, base + "albedo.png")
        save(nrm3, base + "normal.png", False)
        save(orm, base + "orm.png", False)
        print("SET", name, "from", src, "value %.3f -> %.3f" % (lum(col), lum(alb)))


if __name__ == "__main__":
    main()
