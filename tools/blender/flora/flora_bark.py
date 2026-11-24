"""Bark texture sets for the Blender trees: a tileable high-poly bark surface per kind, baked onto a low plane.

  tools/blender/run_guarded.sh blender -b --python tools/blender/flora/flora_bark.py -- --kind oak [--res 1024]

For each kind a heightfield is designed (tileable in u round the stem and v along it: periodic noise, periodic Voronoi
plates, furrows), turned into a real displaced mesh (the tile plus a wrapped margin, about 1.6 M faces), and Cycles bakes
(CPU) from it onto a one-quad low plane:
    bark_<kind>_albedo.png   colour (alpha: ember glow in the charred bark's cracks)
    bark_<kind>_normal.png   tangent-space normal (OpenGL, +Y up), from the geometry
    bark_<kind>_orm.png      r = ambient occlusion (baked from the geometry), g = roughness, b = cavity (furrows 1)
Colours: dark values, jewel accents (teal lichen on oak, rust plates on pine, plum flakes on yew, ember cracks on the char).
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np

import flora_lib as F

# kind: tile size (m round, m along), relief depth (m)
KINDS = {
    "oak": (1.6, 1.6, 0.045),
    "pine": (1.3, 1.3, 0.03),
    "birch": (1.0, 1.0, 0.008),
    "willow": (1.3, 1.3, 0.04),
    "dead": (1.2, 1.2, 0.018),
    "charred": (1.2, 1.2, 0.035),
    "yew": (1.0, 1.0, 0.022),
    "cypress": (0.9, 0.9, 0.02),
}


# --- tileable fields -----------------------------------------------------------------------------------------------

def fbm(n, beta, seed, au=1.0, av=1.0):
    """Periodic noise (FFT-filtered white noise, power ~ 1/k^beta), 0..1; au / av < 1 stretch the features along u / v
    (fibres running up a stem: av small)."""
    rng = np.random.default_rng(seed)
    w = rng.standard_normal((n, n))
    ky = np.fft.fftfreq(n)[:, None] * n / av
    kx = np.fft.fftfreq(n)[None, :] * n / au
    k = np.sqrt(kx * kx + ky * ky)
    k[0, 0] = 1.0
    f = 1.0 / np.power(k, beta * 0.5 + 0.5)
    f[0, 0] = 0.0
    out = np.real(np.fft.ifft2(np.fft.fft2(w) * f))
    out -= out.min()
    return (out / max(out.max(), 1e-9)).astype(np.float32)


def voronoi(u, v, cu, cv, seed, jitter=0.9, aspect=1.0):
    """Periodic Voronoi over coordinate arrays u, v (0..1 wrap): cu x cv cells; aspect > 1 stretches cells along v.
    Returns F1, F2 (in cell units) and the nearest cell's random value 0..1."""
    rng = np.random.default_rng(seed)
    jx = rng.uniform(0.5 - jitter / 2, 0.5 + jitter / 2, (cv, cu)).astype(np.float32)
    jy = rng.uniform(0.5 - jitter / 2, 0.5 + jitter / 2, (cv, cu)).astype(np.float32)
    rid = rng.uniform(0, 1, (cv, cu)).astype(np.float32)
    gu = (u % 1.0) * cu
    gv = (v % 1.0) * cv
    ci = np.floor(gu).astype(np.int32)
    cj = np.floor(gv).astype(np.int32)
    f1 = np.full(u.shape, 1e9, np.float32)
    f2 = np.full(u.shape, 1e9, np.float32)
    idv = np.zeros(u.shape, np.float32)
    rj = int(math.ceil(aspect)) + 1 if aspect > 1 else 1        # stretched cells: look further along the stretch
    ri = int(math.ceil(1.0 / aspect)) + 1 if aspect < 1 else 1
    for dj in range(-rj, rj + 1):
        for di in range(-ri, ri + 1):
            ni = ci + di
            nj = cj + dj
            wi = ni % cu
            wj = nj % cv
            px = ni + jx[wj, wi]
            py = nj + jy[wj, wi]
            dx = gu - px
            dy = (gv - py) / aspect
            d = np.sqrt(dx * dx + dy * dy)
            closer = d < f1
            f2 = np.where(closer, f1, np.minimum(f2, d))
            idv = np.where(closer, rid[wj, wi], idv)
            f1 = np.where(closer, d, f1)
    return f1, f2, idv


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def col(c):
    return np.array(c, np.float32)


def lerpc(a, b, t):
    return a[None, None, :] * (1.0 - t[..., None]) + b[None, None, :] * t[..., None]


# --- the bark designs: height 0..1, albedo rgb, roughness, cavity, glow -------------------------------------------

def design(kind, n):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n
    u = xx
    v = yy
    if kind == "oak":
        wu = (fbm(n, 2.2, 11, 1.0, 0.4) - 0.5) * 0.08
        wv = (fbm(n, 2.4, 12, 0.6, 1.0) - 0.5) * 0.06
        f1, f2, rid = voronoi(u + wu, v + wv, 13, 4, 13, 0.95, aspect=2.2)
        edge = f2 - f1
        ridge = ss(0.0, 0.3, edge)                                # long ridges, deep furrows between them
        cf1, cf2, crid = voronoi(u + wu * 1.5, v + wv, 13, 9, 17, 0.9, aspect=0.55)
        cut = (1.0 - ss(0.0, 0.07, cf2 - cf1)) * (crid > 0.35)      # the ridges broken into blocks
        fine = fbm(n, 1.5, 14, 1.0, 0.3)
        grit = fbm(n, 1.0, 19)
        h = ridge * (0.66 + 0.34 * rid) * (1.0 - 0.55 * cut) + 0.1 * fine + 0.05 * grit
        h = np.clip(h, 0, None)
        cav = 1.0 - ss(0.05, 0.4, h)
        tone = ss(0.2, 0.9, h) * (0.65 + 0.35 * rid) * (0.8 + 0.4 * fine)
        base = lerpc(col((0.018, 0.014, 0.012)), col((0.11, 0.085, 0.068)), tone)
        warm = ss(0.4, 0.8, fbm(n, 2.2, 18))
        base = base * (1 - warm[..., None] * 0.35) + col((0.12, 0.07, 0.045))[None, None] * (warm * tone)[..., None] * 0.35
        lich = ss(0.66, 0.76, fbm(n, 2.6, 15)) * ss(0.45, 0.65, h) * (0.6 + 0.4 * grit)
        sulph = ss(0.8, 0.86, fbm(n, 2.0, 16)) * ss(0.45, 0.65, h)
        alb = base * (1.0 - lich[..., None]) + lerpc(col((0.05, 0.13, 0.11)), col((0.11, 0.21, 0.17)), fine) * lich[..., None]
        alb = alb * (1.0 - sulph[..., None] * 0.5) + col((0.24, 0.22, 0.05))[None, None] * sulph[..., None] * 0.5
        rough = 0.82 + 0.15 * cav - 0.1 * lich
        glow = np.zeros_like(h)
    elif kind == "pine":
        wu = (fbm(n, 2.2, 21, 1.0, 0.6) - 0.5) * 0.08
        f1, f2, rid = voronoi(u + wu, v, 7, 5, 23, 0.9, aspect=1.5)
        edge = f2 - f1
        plate = ss(0.0, 0.12, edge)
        terr = np.floor((fbm(n, 2.0, 24) * 0.6 + rid * 0.6) * 4.0) / 4.0     # layered flakes
        fine = fbm(n, 1.4, 25)
        h = plate * (0.55 + 0.3 * terr + 0.15 * rid) + 0.08 * fine
        cav = 1.0 - ss(0.04, 0.3, h)
        crust = ss(0.45, 0.65, fbm(n, 2.4, 26)) * ss(0.2, 0.4, edge)
        alb = lerpc(col((0.03, 0.018, 0.014)), col((0.29, 0.11, 0.055)), ss(0.04, 0.5, h) * (0.75 + 0.5 * rid))
        alb = alb * (1 - crust[..., None]) + lerpc(col((0.12, 0.11, 0.1)), col((0.21, 0.2, 0.19)), fine) * crust[..., None]
        rough = 0.78 + 0.18 * cav
        glow = np.zeros_like(h)
    elif kind == "birch":
        wv = (fbm(n, 2.4, 31, 0.5, 1.0) - 0.5) * 0.03
        lf1, lf2, lid = voronoi(u, v + wv, 10, 20, 33, 0.8, aspect=0.22)       # short horizontal lenticels
        lmask = (1.0 - ss(0.16, 0.3, lf1)) * (lid > 0.25)
        scars = voronoi(u, v, 4, 3, 35, 0.8, aspect=1.0)
        scar = (1.0 - ss(0.05, 0.14, scars[0])) * (scars[2] > 0.8)
        peel = ss(0.8, 0.85, fbm(n, 2.2, 36, 0.35, 2.5))
        band = fbm(n, 1.6, 37, 0.25, 3.0)
        grit = fbm(n, 1.0, 38)
        h = 0.55 + 0.12 * band + 0.25 * peel - 0.4 * lmask - 0.35 * scar * (0.5 + 0.5 * grit) + 0.04 * grit
        h = np.clip(h, 0, 1)
        cav = np.clip(lmask + scar * 0.8, 0, 1)
        alb = lerpc(col((0.27, 0.28, 0.29)), col((0.44, 0.44, 0.43)), band * 0.3 + grit * 0.7)
        alb = alb * (1 - peel[..., None] * 0.35) + col((0.3, 0.2, 0.15))[None, None] * peel[..., None] * 0.35
        dark = np.clip(lmask * 0.85 + scar, 0, 1)
        alb = alb * (1 - dark[..., None]) + col((0.025, 0.022, 0.025))[None, None] * dark[..., None]
        rough = 0.55 + 0.35 * dark
        glow = np.zeros_like(h)
    elif kind == "willow":
        wu = (fbm(n, 2.1, 41, 1.0, 0.5) - 0.5) * 0.22
        wv = (fbm(n, 2.1, 42, 0.5, 1.0) - 0.5) * 0.16
        jit_ = (fbm(n, 1.8, 45) - 0.5) * 0.25
        a = np.abs(np.sin(np.pi * ((u + wu) * 8 + (v + wv) * 3 + jit_)))
        b = np.abs(np.sin(np.pi * ((u - wu) * 8 - (v + wv) * 3 + 0.3 - jit_)))
        net = np.minimum(a, b) * (0.7 + 0.6 * fbm(n, 2.0, 46))
        fine = fbm(n, 1.4, 43, 1.0, 0.3)
        h = ss(0.05, 0.6, net) * 0.85 + 0.15 * fine
        cav = 1.0 - ss(0.05, 0.45, h)
        lich = ss(0.68, 0.76, fbm(n, 2.4, 44)) * ss(0.4, 0.6, h)
        alb = lerpc(col((0.02, 0.02, 0.018)), col((0.12, 0.11, 0.085)), ss(0.05, 0.7, h) * (0.75 + 0.5 * fine))
        alb = alb * (1 - lich[..., None] * 0.7) + col((0.09, 0.15, 0.13))[None, None] * lich[..., None] * 0.7
        rough = 0.85 + 0.12 * cav
        glow = np.zeros_like(h)
    elif kind == "dead":
        wu = (fbm(n, 2.0, 51, 1.0, 0.3) - 0.5) * 0.05
        grain = fbm(n, 1.2, 52, 1.0, 0.025)
        grain2 = fbm(n, 0.9, 57, 1.0, 0.05)
        f1, f2, _ = voronoi(u + wu, v, 7, 2, 53, 0.9, aspect=5.0)
        crack = 1.0 - ss(0.0, 0.025, f2 - f1)
        knot = voronoi(u, v, 3, 2, 55, 0.8)
        kn = (1.0 - ss(0.05, 0.16, knot[0])) * (knot[2] > 0.6)
        rem = ss(0.7, 0.76, fbm(n, 2.4, 54))                              # bark still clinging in patches
        h = 0.55 + 0.22 * grain + 0.1 * grain2 - 0.55 * crack + 0.18 * rem - 0.2 * kn
        h = np.clip(h, 0, 1)
        cav = np.clip(crack + kn * 0.6 + (1 - grain) * 0.15, 0, 1)
        alb = lerpc(col((0.11, 0.105, 0.1)), col((0.26, 0.25, 0.235)), grain * 0.7 + grain2 * 0.3)
        alb = alb * (1 - rem[..., None]) + col((0.045, 0.035, 0.03))[None, None] * rem[..., None]
        alb = alb * (1 - np.clip(crack + kn * 0.7, 0, 1)[..., None] * 0.85)
        rough = 0.75 + 0.2 * cav
        glow = np.zeros_like(h)
    elif kind == "charred":
        wu = (fbm(n, 2.2, 61, 1.0, 1.0) - 0.5) * 0.06
        f1, f2, rid = voronoi(u + wu, v, 8, 7, 63, 0.85, aspect=1.25)
        edge = f2 - f1
        block = ss(0.0, 0.09, edge)
        dome = 1.0 - np.clip(f1 * 1.4, 0, 1) ** 2
        fine = fbm(n, 1.3, 64)
        h = block * (0.6 + 0.25 * dome + 0.15 * rid) + 0.06 * fine
        cav = 1.0 - ss(0.03, 0.25, h)
        ash = ss(0.55, 0.75, fbm(n, 2.3, 65)) * block
        alb = lerpc(col((0.012, 0.011, 0.011)), col((0.05, 0.046, 0.044)), dome * block)
        alb = alb * (1 - ash[..., None]) + col((0.2, 0.19, 0.18))[None, None] * ash[..., None]
        rough = 0.55 + 0.35 * cav + 0.1 * ash
        live = ss(0.62, 0.68, fbm(n, 2.6, 66))
        glow = (1.0 - ss(0.0, 0.05, edge)) * live
        alb = alb * (1 - glow[..., None]) + col((0.35, 0.08, 0.02))[None, None] * glow[..., None]
    elif kind == "yew":
        wu = (fbm(n, 2.2, 71, 1.0, 0.5) - 0.5) * 0.1
        f1, f2, rid = voronoi(u + wu, v, 6, 3, 73, 0.95, aspect=1.8)
        edge = f2 - f1
        flake = ss(0.0, 0.2, edge)
        fib = fbm(n, 1.4, 74, 1.0, 0.08)
        peeled = rid > 0.55
        h = flake * (0.5 + 0.3 * rid) + 0.2 * fib - 0.25 * peeled * flake
        h = np.clip(h, 0, 1)
        cav = 1.0 - ss(0.05, 0.35, h)
        alb = lerpc(col((0.025, 0.012, 0.01)), col((0.085, 0.05, 0.04)), ss(0.05, 0.6, h) * (0.7 + 0.5 * fib))
        pc = col((0.2, 0.055, 0.025))
        alb = np.where(peeled[..., None], alb * 0.3 + pc[None, None] * 0.7 * (0.6 + 0.4 * fib[..., None]), alb)
        rough = 0.72 + 0.2 * cav
        glow = np.zeros_like(h)
    elif kind == "cypress":
        shear = u + v * 0.12
        fib = fbm(n, 1.5, 81, 1.0, 0.03)
        strip = np.abs(np.sin(np.pi * (shear * 14 + (fbm(n, 2.2, 82, 1.0, 0.2) - 0.5) * 1.5)))
        h = 0.45 * ss(0.0, 0.8, strip) + 0.45 * fib + 0.1 * fbm(n, 1.2, 83)
        cav = 1.0 - ss(0.1, 0.5, h)
        grey = ss(0.68, 0.78, fbm(n, 2.4, 84, 1.0, 0.3))
        alb = lerpc(col((0.05, 0.022, 0.014)), col((0.26, 0.12, 0.07)), ss(0.1, 0.8, h))
        alb = alb * (1 - grey[..., None] * 0.7) + col((0.17, 0.16, 0.15))[None, None] * grey[..., None] * 0.7
        rough = 0.8 + 0.15 * cav
        glow = np.zeros_like(h)
    else:
        raise SystemExit("unknown bark " + kind)
    return h.astype(np.float32), np.clip(alb, 0, 1).astype(np.float32), np.clip(rough, 0, 1).astype(np.float32), \
        np.clip(cav, 0, 1).astype(np.float32), np.clip(glow, 0, 1).astype(np.float32)


# --- photoscanned micro detail ---------------------------------------------------------------------------------------
# CC0 photoscanned bark from ambientCG (CC0 1.0, no attribution required; never committed: only the baked results are), read from
# FLORA_CC0 (a folder of <Set>/<Set>_<1K|2K>-JPG_{Color,Displacement,Roughness}.jpg). The designed heightfield keeps the kind's own
# forms (the ridges, plates, nets); the scan adds the real fine relief, the colour's micro variation and its roughness, graded to the
# kind's palette (its luminance only modulates; a fifth of its hue survives).
SCANS = {"oak": ("Bark016", 0.28), "willow": ("Bark016", 0.24), "pine": ("Bark014", 0.3), "yew": ("Bark014", 0.22),
         "cypress": ("Bark014", 0.2), "dead": ("Bark012", 0.22), "charred": ("Bark012", 0.14)}
CC0 = os.environ.get("FLORA_CC0", "")


def _scan_map(name, kind, n):
    d = os.path.join(CC0, name)
    if not os.path.isdir(d):
        return None
    f = [x for x in os.listdir(d) if x.endswith("_%s.jpg" % kind)]
    if not f:
        return None
    a = F.load_png(os.path.join(d, f[0]))[..., :3]
    while a.shape[0] >= 2 * n:                               # (2K / 1K -> n: box halving keeps it tileable)
        a = (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) * 0.25
    if a.shape[0] != n:
        idx = (np.arange(n) * a.shape[0] // n)
        a = a[np.ix_(idx, idx)]
    return a


def photo_detail(kind, n, h, alb, rough, cav):
    if kind not in SCANS or not CC0:
        return h, alb, rough
    name, k = SCANS[kind]
    col = _scan_map(name, "Color", n)
    disp = _scan_map(name, "Displacement", n)
    rgh = _scan_map(name, "Roughness", n)
    if col is None or disp is None:
        print("FLORA bark: no scan", name)
        return h, alb, rough
    lin = col ** 2.2                                         # (the JPG is sRGB)
    lum = lin @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    sh = disp[..., 0]
    sh = (sh - sh.mean()) / max(sh.std(), 1e-4)
    ridge = 0.35 + 0.65 * (1.0 - cav)                       # the scan's relief rides the designed ridges more than the furrows
    h2 = np.clip(h + sh * k * 0.18 * ridge, 0.0, None).astype(np.float32)
    detail = np.clip(lum / max(lum.mean(), 1e-4), 0.25, 2.5) ** 0.75
    graded = lin * (alb.reshape(-1, 3).mean(axis=0) / np.maximum(lin.reshape(-1, 3).mean(axis=0), 1e-4))
    a2 = np.clip(alb * detail[..., None] * 0.8 + graded * 0.2, 0.0, 1.0).astype(np.float32)
    r2 = rough if rgh is None else np.clip(rough * 0.55 + rgh[..., 0] * 0.45, 0.0, 1.0).astype(np.float32)
    print("FLORA bark: scan detail", name, "for", kind)
    return h2, a2, r2


# --- bake ------------------------------------------------------------------------------------------------------------

def bake(kind, res):
    tw, th, depth = KINDS[kind]
    F.reset()
    sc = F.cycles(8)
    h, alb, rough, cav, glow = design(kind, res)
    h, alb, rough = photo_detail(kind, res, h, alb, rough, cav)
    # the high mesh: the tile and a wrapped margin round it (AO and normals see neighbours across the seam)
    g = res // 2                         # mesh grid: half the texture's resolution, heights sampled from it
    m = g // 8
    nn = g + 2 * m + 1
    idx = (np.arange(nn) - m) % g
    hs = h[::2, ::2]
    H = hs[np.ix_(idx, idx)]
    A = alb[::2, ::2][np.ix_(idx, idx)]
    R = rough[::2, ::2][np.ix_(idx, idx)]
    C = cav[::2, ::2][np.ix_(idx, idx)]
    xs = (np.arange(nn) - m) / g * tw
    ys = (np.arange(nn) - m) / g * th
    X, Y = np.meshgrid(xs, ys)
    # image row 0 is the top: v (along) runs up the image, so the mesh's y runs against the row index
    Yb = th - Y
    co = np.stack([X, Yb, H * depth], axis=2).reshape(-1, 3).astype(np.float32)
    me = bpy.data.meshes.new("BarkHigh")
    me.vertices.add(nn * nn)
    me.vertices.foreach_set("co", co.reshape(-1))
    q = np.arange((nn - 1) * (nn - 1))
    r0 = q // (nn - 1)
    c0 = q % (nn - 1)
    a = r0 * nn + c0
    quads = np.stack([a, a + nn, a + nn + 1, a + 1], axis=1).astype(np.int32)    # counter-clockwise seen from +Z (y flipped)
    me.loops.add(quads.size)
    me.polygons.add(len(quads))
    me.loops.foreach_set("vertex_index", quads.reshape(-1))
    me.polygons.foreach_set("loop_start", (np.arange(len(quads)) * 4).astype(np.int32))
    me.polygons.foreach_set("loop_total", np.full(len(quads), 4, np.int32))
    me.update(calc_edges=True)
    me.validate()
    for poly in me.polygons[:1]:
        if poly.normal.z < 0:
            me.flip_normals()
    ca = me.color_attributes.new("Alb", "FLOAT_COLOR", "POINT")
    ca.data.foreach_set("color", np.concatenate([A.reshape(-1, 3), np.ones((nn * nn, 1), np.float32)], axis=1).reshape(-1))
    cb = me.color_attributes.new("Rc", "FLOAT_COLOR", "POINT")
    cb.data.foreach_set("color", np.stack([R.reshape(-1), C.reshape(-1), np.zeros(nn * nn), np.ones(nn * nn)], axis=1).astype(np.float32).reshape(-1))
    hi = bpy.data.objects.new("BarkHigh", me)
    sc.collection.objects.link(hi)
    mh = bpy.data.materials.new("hi")
    mh.use_nodes = True
    nt = mh.node_tree
    for nd in list(nt.nodes):
        if nd.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(nd)
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "Alb"
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(attr.outputs["Color"], em.inputs[0])
    nt.links.new(em.outputs[0], next(nd for nd in nt.nodes if nd.type == "OUTPUT_MATERIAL").inputs[0])
    me.materials.append(mh)
    # the low plane: one quad over the tile
    lo_me = bpy.data.meshes.new("BarkLow")
    lo_me.from_pydata([(0, 0, depth * 0.5), (tw, 0, depth * 0.5), (tw, th, depth * 0.5), (0, th, depth * 0.5)], [], [(0, 1, 2, 3)])
    uvl = lo_me.uv_layers.new(name="UVMap")
    for li, uvv in enumerate([(0, 0), (1, 0), (1, 1), (0, 1)]):
        uvl.data[li].uv = uvv
    lo = bpy.data.objects.new("BarkLow", lo_me)
    sc.collection.objects.link(lo)
    ml = bpy.data.materials.new("lo")
    ml.use_nodes = True
    tex = ml.node_tree.nodes.new("ShaderNodeTexImage")
    ml.node_tree.nodes.active = tex
    lo_me.materials.append(ml)
    w = sc.world or bpy.data.worlds.new("W")
    sc.world = w
    w.light_settings.distance = depth * 2.5
    bpy.ops.object.select_all(action="DESELECT")
    hi.select_set(True)
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    bk = sc.render.bake
    bk.use_selected_to_active = True
    bk.cage_extrusion = depth * 1.2
    bk.max_ray_distance = depth * 3.0
    bk.margin = 0

    def run(btype, name, srgb, samples, **kw):
        im = bpy.data.images.new(name, res, res, alpha=False, float_buffer=True)
        im.colorspace_settings.name = "Non-Color"
        tex.image = im
        sc.cycles.samples = samples
        for k, vv in kw.items():
            setattr(bk, k, vv)
        bpy.ops.object.bake(type=btype)
        a = np.empty(res * res * 4, np.float32)
        im.pixels.foreach_get(a)
        return np.flipud(a.reshape(res, res, 4))

    nrm = run("NORMAL", "n", False, 4, normal_space="TANGENT", normal_r="POS_X", normal_g="POS_Y", normal_b="POS_Z")
    ao = run("AO", "ao", False, 48)
    albb = run("EMIT", "alb", True, 4)
    attr.attribute_name = "Rc"
    rc = run("EMIT", "rc", False, 4)
    # albedo: the bake carries linear values; the PNG is sRGB
    aout = np.concatenate([albb[..., :3] ** (1 / 2.2), glow[..., None]], axis=2) if kind == "charred" else albb[..., :3] ** (1 / 2.2)
    F.save_png(os.path.join(F.TEX, "bark_%s_albedo.png" % kind), aout, True)
    F.save_png(os.path.join(F.TEX, "bark_%s_normal.png" % kind), nrm[..., :3], False)
    orm = np.stack([ao[..., 0] * 0.85 + 0.15, rc[..., 0], rc[..., 1]], axis=2)
    F.save_png(os.path.join(F.TEX, "bark_%s_orm.png" % kind), orm, False)
    print("FLORA bark", kind, res, "ao mean %.2f" % ao[..., 0].mean())
    F.save_blend(os.path.join(F.BLEND, "bark_%s.blend" % kind))


def preview(kinds):
    """Trunk-like cylinders of each set side by side under the night stage (one sheet)."""
    F.reset()
    F.night_stage(True)
    objs = []
    for i, kind in enumerate(kinds):
        mb = F.MB()
        x = (i - (len(kinds) - 1) / 2) * 1.25
        pts = [F.Vector((x, 0, z * 0.25 - 0.2)) for z in range(13)]
        F.sweep(mb, pts, [0.42] * 13, 24, tile=KINDS[kind][:2], ao=lambda p, d, k: 1.0,
                moss=lambda p, d, k: max(0.0, 0.7 - p.z * 0.6) * max(0.0, d.z + 0.4))
        ob = mb.build("Trunk_" + kind, F.bark_material(kind))
        for p in ob.data.polygons:
            p.use_smooth = True
        objs.append(ob)
    w = len(kinds) * 1.25
    F.closeup(os.path.join(F.REVIEW, "bark_sheet.png"), (0.0, -w * 1.45, 1.5), (0.0, 0, 1.3), res=(1280, 640), lens=50, samples=48)


if __name__ == "__main__":
    a = F.args()
    kind = a.get("kind", "oak")
    if a.get("stage", "bake") == "bake":
        bake(kind, int(a.get("res", 1024)))
    else:
        preview(list(KINDS) if kind == "all" else kind.split(","))
