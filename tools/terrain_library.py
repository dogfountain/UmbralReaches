#!/usr/bin/env python3
"""The Realm's ground layers from CC0 photoscanned PBR sets (docs/world_aaa/terrain_surfaces.md).

Packs two Texture2DArray strips for world/realm/realm_ground.gdshader (layer i is rows i*S .. (i+1)*S - 1):
  art/textures/land_albedo.png   RGB albedo (sRGB, graded to the night palette), A height (0..1, the blend's height map)
  art/textures/land_normal.png   RG tilt (x along +u, z along +v; 0.5 = flat), B roughness, A ambient occlusion

The sources are Poly Haven and ambientCG sets (CC0), downloaded at 2K JPG by the caller into SRC/<asset id>/ as
Diffuse.jpg, nor_gl.jpg, Rough.jpg, AO.jpg, Displacement.jpg (never into the repo). Each layer is
  - box-filtered 2K -> 1K (exactly 2:1, so the tile stays seamless),
  - flattened: the scan's large-scale light and blotches are divided out (a wrapped Gaussian of the luminance), so a
    tile does not show its own pattern across a field,
  - graded: saturation, a hue multiplier and a target mean linear luminance (the ground stays as dark as before: the
    old procedural layers sat at 0.02-0.06; the night's grade and brightness are the shader's),
  - its height normalised to the 2nd..98th percentile, its normal map re-expressed as a tilt (GL green is +v up in
    the image, the shader's z runs down it) and scaled.
Run (deps: numpy, Pillow; e.g. a scratch venv):
  python3 tools/terrain_library.py --src <folder with the sets> [--size 1024]
then `godot --headless --path . --import --quit` (the .import files keep their uids; slices/vertical is set here).
Prints the per-layer mean of the normal strip (NRM_MEAN in the shader: the far field's flat stand-in).
"""
import argparse
import os
import re
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# id, source, set, URL, target mean linear luminance, saturation, hue multiplier (linear rgb), flatten (0..1),
# normal strength, roughness (scale, bias)
PH = "https://polyhaven.com/a/"
ACG = "https://ambientcg.com/view?id="
LAYERS = [
    ("turf",        "forrest_ground_01",            PH, 0.046, 1.25, (0.86, 1.04, 0.80), 0.75, 1.0, (1.0, 0.0)),
    ("heath",       "forest_leaves_04",             PH, 0.050, 1.10, (1.02, 0.96, 0.95), 0.70, 1.0, (1.0, 0.0)),
    ("litter",      "forest_leaves_02",             PH, 0.036, 1.15, (0.95, 1.02, 0.90), 0.70, 1.0, (1.0, 0.0)),
    ("mud",         "brown_mud_02",                 PH, 0.022, 1.00, (0.98, 1.00, 1.02), 0.65, 1.1, (0.9, 0.0)),
    ("ash",         "burned_ground_01",             PH, 0.022, 0.55, (1.00, 0.98, 1.02), 0.60, 1.0, (1.0, 0.0)),
    ("scree",       "rocks_ground_01",              PH, 0.052, 0.70, (0.95, 0.97, 1.05), 0.55, 1.2, (1.0, 0.0)),
    ("flagstone",   "monastery_stone_floor",        PH, 0.046, 0.80, (1.00, 0.98, 0.98), 0.45, 1.2, (1.0, 0.0)),
    ("path",        "rocky_trail",                  PH, 0.046, 1.00, (1.00, 0.97, 0.93), 0.65, 1.1, (1.0, 0.0)),
    ("cliff",       "cliff_side",                   PH, 0.060, 0.35, (0.98, 0.96, 1.08), 0.50, 1.3, (1.0, 0.0)),
    ("moss",        "Ground037",                    ACG, 0.040, 1.20, (0.80, 1.06, 0.78), 0.70, 1.0, (1.0, 0.0)),
    ("bracken",     "forest_floor",                 PH, 0.038, 1.15, (1.04, 0.95, 0.90), 0.55, 1.0, (1.0, 0.0)),
    ("soil",        "forest_ground_04",             PH, 0.030, 1.00, (1.00, 0.98, 0.96), 0.65, 1.1, (1.0, 0.0)),
    ("pebbles",     "ganges_river_pebbles",         PH, 0.050, 0.80, (0.97, 0.98, 1.02), 0.45, 1.2, (1.0, 0.0)),
    ("cobbles",     "cobblestone_floor_08",         PH, 0.050, 0.55, (1.08, 1.00, 0.86), 0.40, 1.2, (1.0, 0.0)),
    ("chalk",       "Ground091",                    ACG, 0.140, 0.35, (1.00, 1.00, 1.03), 0.60, 1.0, (1.0, 0.0)),
    ("salt",        "mud_cracked_dry_riverbed_002", PH, 0.360, 0.15, (1.00, 1.00, 1.04), 0.70, 0.9, (0.9, 0.0)),
    ("bone",        "shell_floor_01",               PH, 0.110, 0.30, (1.05, 1.00, 0.92), 0.65, 1.0, (1.0, 0.0)),
    ("clay",        "red_laterite_soil_stones",     PH, 0.034, 1.30, (1.10, 0.92, 0.88), 0.70, 1.0, (1.0, 0.0)),
    ("basalt",      "dark_rock_02",                 PH, 0.013, 0.30, (0.98, 0.98, 1.04), 0.50, 1.3, (0.9, 0.0)),
    ("peat",        "mud_forest",                   PH, 0.016, 0.90, (0.98, 0.96, 1.04), 0.70, 1.0, (1.0, 0.0)),
    ("moorturf",    "sparse_grass",                 PH, 0.040, 1.10, (1.02, 1.00, 0.86), 0.75, 1.0, (1.0, 0.0)),
    ("chalkrock",   "rock_boulder_dry",             PH, 0.190, 0.30, (1.00, 1.00, 1.04), 0.55, 1.2, (1.0, 0.0)),
]


def lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0.0, 1.0)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1.0 / 2.4) - 0.055)


def load(path, size, mode):
    im = Image.open(path).convert(mode)
    w = im.size[0]
    while w >= size * 2:
        im = im.reduce(2)               # 2x2 box: wrap-safe for a tileable source
        w = im.size[0]
    if im.size[0] != size:
        im = im.resize((size, size), Image.LANCZOS)
    return np.asarray(im).astype(np.float32) / 255.0


def wrap_blur(a, sigma):
    """Gaussian blur on a torus (FFT), so a tileable map stays tileable."""
    n = a.shape[0]
    f = np.fft.fftfreq(n)
    g = np.exp(-2.0 * (np.pi * sigma) ** 2 * (f[:, None] ** 2 + f[None, :] ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def layer(src, spec, size):
    name, asset, _, lum_t, sat, hue, flat, nstr, rough_k = spec
    d = os.path.join(src, asset)
    col = lin(load(os.path.join(d, "Diffuse.jpg"), size, "RGB"))
    # flatten the scan's broad light: divide luminance by its wrapped blur (1/6 of a tile), partly
    lum = col @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    blur = wrap_blur(lum, size / 6.0)
    k = np.power(np.maximum(blur, 1e-4) / max(lum.mean(), 1e-4), -flat)
    col = col * k[..., None]
    # saturation and hue in linear light, then the target mean luminance
    lum = col @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    col = lum[..., None] + (col - lum[..., None]) * sat
    col = np.maximum(col, 0.0) * np.array(hue, np.float32)
    lum = col @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    col = col * (lum_t / max(lum.mean(), 1e-5))
    # height
    hp = os.path.join(d, "Displacement.jpg")
    h = load(hp, size, "L") if os.path.exists(hp) else lum / max(lum.max(), 1e-5)
    lo, hi = np.percentile(h, 2), np.percentile(h, 98)
    h = np.clip((h - lo) / max(hi - lo, 1e-4), 0.0, 1.0)
    # normal (OpenGL: +x right, +y up the image) -> tilt along +u and +v (v runs down the image)
    n = load(os.path.join(d, "nor_gl.jpg"), size, "RGB") * 2.0 - 1.0
    n[..., 0] *= nstr
    n[..., 1] *= nstr
    n /= np.linalg.norm(n, axis=-1, keepdims=True) + 1e-6
    tx, tz = n[..., 0], -n[..., 1]
    r = load(os.path.join(d, "Rough.jpg"), size, "L") * rough_k[0] + rough_k[1]
    ap = os.path.join(d, "AO.jpg")
    ao = load(ap, size, "L") if os.path.exists(ap) else np.clip(0.55 + h * 0.6, 0.0, 1.0)
    # the sets bake their AO at very different strengths (means 0.48 to 0.97): bring each to a mean of about 0.8 so the
    # shader's cavity term darkens crevices alike on every layer
    ao = np.clip(1.0 - (1.0 - ao) * (0.2 / max(1.0 - ao.mean(), 0.05)), 0.0, 1.0)
    alb = np.dstack([srgb(col), h])
    nrm = np.dstack([tx * 0.5 + 0.5, tz * 0.5 + 0.5, np.clip(r, 0.0, 1.0), ao])
    return alb, nrm


def set_slices(path, n):
    p = path + ".import"
    if not os.path.exists(p):
        return
    s = open(p).read()
    s = re.sub(r"slices/vertical=\d+", "slices/vertical=%d" % n, s)
    open(p, "w").write(s)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True)
    ap.add_argument("--size", type=int, default=1024)
    ap.add_argument("--out", default=os.path.join(ROOT, "art", "textures"))
    a = ap.parse_args()
    S = a.size
    alb = np.zeros((S * len(LAYERS), S, 4), np.float32)
    nrm = np.zeros((S * len(LAYERS), S, 4), np.float32)
    means = []
    for i, spec in enumerate(LAYERS):
        la, ln = layer(a.src, spec, S)
        alb[i * S:(i + 1) * S] = la
        nrm[i * S:(i + 1) * S] = ln
        means.append(ln.reshape(-1, 4).mean(0))
        print("layer %2d %-10s %-30s height mean %.2f" % (i, spec[0], spec[1], la[..., 3].mean()), file=sys.stderr)
    pa = os.path.join(a.out, "land_albedo.png")
    pn = os.path.join(a.out, "land_normal.png")
    Image.fromarray((np.clip(alb, 0, 1) * 255.0 + 0.5).astype(np.uint8), "RGBA").save(pa, optimize=False, compress_level=6)
    Image.fromarray((np.clip(nrm, 0, 1) * 255.0 + 0.5).astype(np.uint8), "RGBA").save(pn, optimize=False, compress_level=6)
    set_slices(pa, len(LAYERS))
    set_slices(pn, len(LAYERS))
    print("const vec4 NRM_MEAN[%d] = vec4[](%s);" % (len(LAYERS), ", ".join(
        "vec4(0.5, 0.5, %.3f, %.3f)" % (m[2], m[3]) for m in means)))


if __name__ == "__main__":
    main()
