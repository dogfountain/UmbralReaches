"""Set the AO channel (red) of the easy atlases' ORM maps to 1.0: the Cycles AO bake of a selected-to-active pass came back black (the high
copy's own surface shades the low), and the vertex AO is already in each atlas's albedo. Roughness (green) and metal (blue) stay.
  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/fix_orm.py -- name name ...
"""
import bpy
import numpy as np
import os
import sys

names = sys.argv[sys.argv.index("--") + 1:]
ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".."))
for n in names:
    p = os.path.join(ROOT, "art", "textures", "props_w2", n + "_orm.png")
    im = bpy.data.images.load(p)
    im.colorspace_settings.name = 'Non-Color'
    w, h = im.size
    a = np.array(im.pixels[:], dtype=np.float32).reshape(h, w, 4)
    print("ORM", n, "AO mean", float(a[..., 0].mean()), "rough", float(a[..., 1].mean()), "metal", float(a[..., 2].mean()))
    a[..., 0] = 1.0
    im.pixels[:] = a.ravel()
    im.filepath_raw = p
    im.file_format = 'PNG'
    im.save()
