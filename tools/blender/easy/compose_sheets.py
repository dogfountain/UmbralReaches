"""One review sheet per family: its Blender night renders (top row) and its in-game stills (bottom row), each 640 x 360, side by side.
  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/compose_sheets.py -- <easy_models dir> <game dir> <out dir>
"""
import bpy
import numpy as np
import os
import sys

root, game, out = sys.argv[sys.argv.index("--") + 1:][:3]
W, H = 640, 360
FAM = {"lamps": ("lamps/village_lamps_0*", "easy_lamp_"), "fires": ("fires/fires_0*", "easy_fires"), "graves": ("graves/graves_0*", "easy_graves"),
       "hidden_clues": ("hidden_clues/hidden_clues_0*", "easy_clues"), "fences": ("fences/fences_0*", "easy_fences"),
       "site_clutter": ("site_clutter/site_clutter_0*", "easy_clutter"), "bounty": ("bounty_post/bounty_post_0*", None),
       "wood": (None, "easy_wood")}
os.makedirs(out, exist_ok=True)


def load(path):
    im = bpy.data.images.load(path)
    im.scale(W, H)
    a = np.array(im.pixels[:], dtype=np.float32).reshape(H, W, 4)
    bpy.data.images.remove(im)
    return a


for fam, (bprefix, gprefix) in FAM.items():
    import glob
    b = sorted(glob.glob(os.path.join(root, bprefix + ".png")))[:3] if bprefix else []
    g = sorted(f for f in glob.glob(os.path.join(game, "*.png")) if gprefix and os.path.basename(f).startswith(gprefix))[:3]
    cols = max(len(b), len(g), 1)
    sheet = np.zeros((H * 2, W * cols, 4), dtype=np.float32)
    sheet[..., 3] = 1.0
    for i, f in enumerate(b):
        sheet[H:H * 2, W * i:W * (i + 1)] = load(f)        # (image rows run bottom-up: the Blender renders go on the lower half here, the game above)
    for i, f in enumerate(g):
        sheet[0:H, W * i:W * (i + 1)] = load(f)
    im = bpy.data.images.new(fam, W * cols, H * 2, alpha=False)
    im.pixels[:] = sheet.ravel()
    im.filepath_raw = os.path.join(out, fam + "_sheet.png")
    im.file_format = 'PNG'
    im.save()
    print("SHEET", fam, len(b), len(g))
