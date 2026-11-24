"""Tileable rock surfaces for the rock library (rocks.py --stage tiles [--scans DIR]): per stone a seamless 1024 px tile
covering 2 m. With --scans, graded from CC0 photoscans (ambientCG, a local folder; SCANS below): desaturated, levelled and
hue-shifted to the game's palette, their GL normal, roughness and displacement packed. Without, synthesised spectrally (every field is periodic by construction: FFT-filtered noise, Voronoi on a wrapped jittered
grid), written as
  art/textures/rocks/rk_<stone>_albedo.png   sRGB colour (the shader's style tint multiplies it)
  art/textures/rocks/rk_<stone>_detail.png   R,G tangent normal x,y; B roughness; A height
Stones: granite (speckled feldspar / quartz / biotite, mottled, hairline joints, pits), basalt (dark fine grain,
vesicles, a brown weathering rind), chalk (pale, soft, flint nodules), ash (dark porous tuff, soot), moss (cushion moss).
"""
import os
import numpy as np

S = 1024
TILE_M = 2.0


def _rng(seed):
    return np.random.default_rng(seed)


def spectral(rng, beta=2.0, lo=1.0, hi=None, n=S):
    """Periodic fractal noise, zero mean, unit std: white noise shaped by 1/f^(beta/2) between lo and hi cycles/tile."""
    w = rng.standard_normal((n, n))
    F = np.fft.fft2(w)
    fx = np.fft.fftfreq(n) * n
    f = np.sqrt(fx[None, :] ** 2 + fx[:, None] ** 2)
    f[0, 0] = 1.0
    amp = f ** (-beta / 2.0)
    amp[f < lo] = 0.0
    if hi:
        amp *= np.exp(-(f / hi) ** 2)
    out = np.real(np.fft.ifft2(F * amp))
    out -= out.mean()
    return out / (out.std() + 1e-9)


def voronoi(rng, cells, n=S, warp=0.0):
    """Periodic Voronoi on a jittered grid of cells x cells: returns (F1, F2, cell id) per pixel (distances in cells).
    warp > 0 bends the cell walls by a periodic noise field (in cells), so joints waver instead of running straight."""
    pts = rng.random((cells, cells, 2))
    ids = rng.random((cells, cells))
    y, x = np.mgrid[0:n, 0:n].astype(np.float32) * (cells / n)
    if warp > 0.0:
        x = x + spectral(rng, 2.2, 2, 90, n).astype(np.float32) * warp
        y = y + spectral(rng, 2.2, 2, 90, n).astype(np.float32) * warp
    cx = np.floor(x).astype(int)
    cy = np.floor(y).astype(int)
    f1 = np.full((n, n), 9.0, np.float32)
    f2 = np.full((n, n), 9.0, np.float32)
    cid = np.zeros((n, n), np.float32)
    for oy in (-1, 0, 1):
        for ox in (-1, 0, 1):
            gx = (cx + ox) % cells
            gy = (cy + oy) % cells
            px = cx + ox + pts[gy, gx, 0]
            py = cy + oy + pts[gy, gx, 1]
            d = np.sqrt((px - x) ** 2 + (py - y) ** 2)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            cid = np.where(closer, ids[gy, gx], cid)
            f1 = np.where(closer, d, f1)
    return f1, f2, cid


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def normal_from(h, strength):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5
    nx, ny = -dx * strength, dy * strength
    nz = np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    return nx / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5


def lerp(a, b, t):
    return a + (b - a) * t[..., None] if np.ndim(t) == 2 else a + (b - a) * t


def palette(c):
    return np.array(c, np.float32)[None, None, :]


def granite(seed=11):
    r = _rng(seed)
    mott = spectral(r, 2.6, 1, 40)
    mid = spectral(r, 2.0, 4, 160)
    fine = spectral(r, 1.2, 60, 500)
    # mineral grains: three populations of small Voronoi cells (feldspar pale/rose, biotite black, quartz glassy grey)
    g1, g2, gid = voronoi(r, 120)
    grain_edge = sstep(0.0, 0.15, g2 - g1)
    f1, f2, fid = voronoi(r, 260)
    col = palette((0.37, 0.355, 0.36)) * (1.0 + 0.13 * mott[..., None]) * (1.0 + 0.06 * mid[..., None])   # neutral-warm: the moon brings the blue
    feld = (gid < 0.2) * sstep(0.0, 0.2, g2 - g1)                 # pale rose feldspar crystals, 1-2 cm
    bio = (fid > 0.88) * 1.0                                       # biotite flecks, a few mm
    qtz = (fid < 0.2) * 1.0
    col = lerp(col, col * palette((1.32, 1.24, 1.22)), feld)
    col = lerp(col, col * palette((0.55, 0.55, 0.6)), bio)
    col = lerp(col, col * palette((1.1, 1.12, 1.16)), qtz * 0.6)
    col *= (0.93 + 0.07 * grain_edge)[..., None]
    # hairline joints (a sparse crack network at ~30 cm) and spall pits
    j1, j2, jid = voronoi(r, 6, warp=0.22)
    joint = (1.0 - sstep(0.0, 0.016, j2 - j1)) * (jid > 0.55) * sstep(-0.3, 0.6, spectral(r, 2.0, 2, 60))
    p1, _, pid = voronoi(r, 40)
    pit = (1.0 - sstep(0.0, 0.22, p1)) * (pid > 0.8)
    h = 0.5 + 0.10 * mott + 0.08 * mid + 0.03 * fine - 0.25 * joint - 0.18 * pit + 0.03 * feld
    col *= (1.0 - 0.35 * joint)[..., None] * (1.0 - 0.25 * pit)[..., None]
    rough = 0.82 - 0.14 * qtz + 0.05 * mid
    return col, h, rough, 7.0


def basalt(seed=23):
    r = _rng(seed)
    mott = spectral(r, 2.4, 1, 40)
    mid = spectral(r, 1.8, 6, 200)
    fine = spectral(r, 1.0, 80, 500)
    v1, _, vid = voronoi(r, 70)
    ves = (1.0 - sstep(0.0, 0.3, v1)) * (vid > 0.62)          # gas vesicles
    rind = sstep(-0.2, 0.9, mott)                              # brown weathering rind in patches
    col = palette((0.12, 0.125, 0.14)) * (1.0 + 0.1 * mid[..., None] + 0.05 * fine[..., None])
    col = lerp(col, palette((0.2, 0.15, 0.12)), rind * 0.55)
    col *= (1.0 - 0.6 * ves)[..., None]
    j1, j2, jid = voronoi(r, 5, warp=0.18)
    joint = (1.0 - sstep(0.0, 0.012, j2 - j1)) * (jid > 0.4)
    col *= (1.0 - 0.5 * joint)[..., None]
    h = 0.5 + 0.07 * mott + 0.06 * mid + 0.025 * fine - 0.3 * ves - 0.2 * joint
    rough = 0.62 + 0.18 * rind + 0.1 * ves
    return col, h, rough, 6.0


def chalk(seed=37):
    r = _rng(seed)
    mott = spectral(r, 2.8, 1, 30)
    mid = spectral(r, 2.0, 3, 120)
    fine = spectral(r, 1.4, 40, 400)
    f1, _, fid = voronoi(r, 9)
    flint = (1.0 - sstep(0.12, 0.26, f1)) * (fid > 0.7)        # dark flint nodules
    col = palette((0.66, 0.65, 0.6)) * (1.0 + 0.08 * mott[..., None] + 0.05 * mid[..., None])
    col = lerp(col, palette((0.1, 0.1, 0.12)), flint * 0.9)
    stain = sstep(0.5, 1.6, mott)
    col = lerp(col, palette((0.48, 0.44, 0.34)), stain * 0.4)
    j1, j2, jid = voronoi(r, 6, warp=0.22)
    joint = (1.0 - sstep(0.0, 0.015, j2 - j1)) * (jid > 0.45)
    col *= (1.0 - 0.45 * joint)[..., None]
    h = 0.5 + 0.08 * mott + 0.06 * mid + 0.02 * fine + 0.12 * flint - 0.25 * joint
    rough = 0.9 - 0.35 * flint
    return col, h, rough, 5.0


def ash(seed=41):
    r = _rng(seed)
    mott = spectral(r, 2.4, 1, 40)
    mid = spectral(r, 1.8, 5, 200)
    v1, _, vid = voronoi(r, 120)
    ves = (1.0 - sstep(0.0, 0.35, v1)) * (vid > 0.5)
    soot = sstep(0.0, 1.2, mott)
    col = palette((0.2, 0.17, 0.17)) * (1.0 + 0.12 * mid[..., None])
    col = lerp(col, palette((0.05, 0.045, 0.05)), soot * 0.7)
    col = lerp(col, palette((0.34, 0.2, 0.14)), sstep(1.2, 2.2, -mott) * 0.5)        # rust-baked patches
    col *= (1.0 - 0.55 * ves)[..., None]
    h = 0.5 + 0.08 * mott + 0.07 * mid - 0.3 * ves
    rough = 0.9 - 0.25 * soot
    return col, h, rough, 6.0


def moss(seed=53):
    r = _rng(seed)
    mott = spectral(r, 2.4, 1, 30)
    v1, v2, vid = voronoi(r, 90)
    cush = np.sqrt(np.clip(1.0 - v1 * 1.25, 0.0, 1.0))            # cushions
    tips = spectral(r, 0.8, 120, 500)
    col = lerp(palette((0.035, 0.16, 0.05)), palette((0.16, 0.26, 0.05)), np.clip(0.5 + 0.35 * mott, 0, 1))
    col = lerp(col, palette((0.02, 0.09, 0.06)), np.clip(vid * 0.6, 0, 1))      # emerald to deep teal-green cushions
    col *= (0.55 + 0.45 * cush)[..., None] * (1.0 + 0.12 * tips[..., None])
    h = 0.35 + 0.45 * cush + 0.05 * tips + 0.05 * mott
    rough = 0.92 - 0.06 * cush
    return col, h, rough, 5.0


STONES = {"granite": granite, "basalt": basalt, "chalk": chalk, "ash": ash, "moss": moss}


def save_png(path, arr, srgb):
    import bpy
    h, w, c = arr.shape
    rgba = np.ones((h, w, 4), np.float32)
    rgba[..., :c] = arr
    # (a byte image's pixels are its stored values: the arrays are authored in display (sRGB) values, kept as they are)
    im = bpy.data.images.new(os.path.basename(path), w, h, alpha=(c == 4), float_buffer=False, is_data=not srgb)
    if c == 4:
        im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(np.flipud(rgba).ravel())
    im.filepath_raw = path
    im.file_format = "PNG"
    im.save()


# --- photoscanned sources (CC0, ambientCG; read from a local folder, never committed: only the graded tiles are) -----------
# stone -> (set, desaturate 0..1, target mean luminance, hue multiplier, keep the source's own colour accents 0..1)
SCANS = {
    "granite": ("Rock030", 0.55, 0.30, (1.0, 0.97, 1.0), 0.0),
    "basalt": ("Rock058", 0.85, 0.12, (0.95, 0.97, 1.05), 0.0),
    "ash": ("Rock058", 0.6, 0.15, (1.05, 0.95, 0.92), 0.6),      # its orange oxidation veins kept: the rift's burnt rock
    "chalk": ("Travertine009", 0.55, 0.58, (1.0, 0.99, 0.96), 0.0),
    "moss": ("Moss002", 0.0, 0.10, (0.75, 1.0, 0.82), 0.0),       # towards emerald, dark
}


def _load(path, srgb):
    import bpy
    im = bpy.data.images.load(path, check_existing=False)
    im.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    w, h = im.size
    a = np.empty(w * h * 4, np.float32)
    im.pixels.foreach_get(a)
    bpy.data.images.remove(im)
    a = np.flipud(a.reshape(h, w, 4))
    if srgb:      # Blender hands float pixels linear: back to display values
        c = np.clip(a[..., :3], 0, 1)
        a[..., :3] = np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)
    while a.shape[0] > S:          # box down to the tile size (a seamless source stays seamless)
        a = 0.25 * (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2])
    return a


def from_scan(src, nm):
    import glob
    st, desat, mean, hue, keep = SCANS[nm]

    def find(kind):
        f = sorted(glob.glob(os.path.join(src, st, "%s_*_%s.jpg" % (st, kind))))
        return f[-1] if f else ""
    col = _load(find("Color"), True)[..., :3]
    nrm = _load(find("NormalGL"), False)
    rgh = _load(find("Roughness"), False)[..., 0] if find("Roughness") else np.full(col.shape[:2], 0.85, np.float32)
    hgt = _load(find("Displacement"), False)[..., 0]
    lum = col @ np.array([0.3, 0.59, 0.11], np.float32)
    grey = lum[..., None] * np.ones(3, np.float32)
    out = grey + (col - grey) * (1.0 - desat)
    if keep > 0.0:      # the source's saturated accents (veins) come back
        sat = np.clip((col.max(-1) - col.min(-1)) * 3.0, 0, 1)[..., None]
        out = out + (col - out) * sat * keep
    out = out * np.array(hue, np.float32) * (mean / max(float(lum.mean()), 1e-3))
    h = (hgt - hgt.min()) / max(float(hgt.max() - hgt.min()), 1e-6)
    det = np.stack([nrm[..., 0], nrm[..., 1], np.clip(rgh, 0, 1), h], -1).astype(np.float32)
    return np.clip(out, 0, 1).astype(np.float32), det


def stage_tiles(out_dir, only, scans=""):
    os.makedirs(out_dir, exist_ok=True)
    for nm, fn in STONES.items():
        if only and nm not in only:
            continue
        if scans:
            col, det = from_scan(scans, nm)
            save_png(os.path.join(out_dir, "rk_%s_albedo.png" % nm), col, True)
            save_png(os.path.join(out_dir, "rk_%s_detail.png" % nm), det, False)
            print("ROCKS tile", nm, "from", SCANS[nm][0], "albedo mean", np.round(col.reshape(-1, 3).mean(0), 3))
            continue
        col, h, rough, nstr = fn()
        h = (h - h.min()) / max(h.max() - h.min(), 1e-6)
        nx, ny = normal_from(h, nstr * S / 256.0)
        det = np.stack([nx, ny, np.clip(rough, 0, 1), h], -1).astype(np.float32)
        save_png(os.path.join(out_dir, "rk_%s_albedo.png" % nm), np.clip(col, 0, 1).astype(np.float32), True)
        save_png(os.path.join(out_dir, "rk_%s_detail.png" % nm), det, False)
        print("ROCKS tile", nm, "albedo mean", np.round(col.reshape(-1, 3).mean(0), 3))
