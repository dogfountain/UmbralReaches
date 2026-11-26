"""The Realm's ground cover and bushes, authored in Blender: grass by biome, tall grass, heather, ferns, reeds, cattails,
shrubs, brambles, gorse and dead scrub.

  tools/blender/run_guarded.sh blender -b --python tools/blender/flora/flora_ground.py -- --kind grass --stage build
      stages: build (every variant of the kind into art/models/flora/ground_<kind>.glb, .blend saved), review (a night
      turntable of the variants in a row and a close-up at a walker's eye)

Grass is real geometry, not cards: each blade is a tapering, curving, slightly twisted strip (4-5 rows) mapped across the
ground atlas's blade cell, with its stiffness gradient (UV2.x: 0 at the root -> 1 at the tip), its own phase (UV2.y), the
clump's occlusion, a tip tint and a glow share (CUSTOM0: r, g, b; a = glow hue, 0 ember -> 1 wisp). Normals are bent up and
out of the clump so a tuft shades round. Ferns, heather and seed heads are cards on the ground atlas; bushes are stems (bark)
with leaf-atlas cards like a small tree. Variant ids (what TreeGen / the flora place):
    grass_<b*3+k>   b: 0 meadow, 1 heath, 2 fen, 3 ash, 4 oldforest, 5 crag; k: 0..2
    tallgrass_0..2 (meadow panicles, moor amber, fen sedge), heather_0..2, fern_0..2 (fern, bracken, tall fern),
    reeds_0..1, cattail_0, shrub_0..2, bramble_0..1, gorse_0..1, deadbush_0..1
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector

import flora_lib as F
from flora_lib import Vector as V

BIOMES = ["meadow", "heath", "fen", "ash", "oldforest", "crag"]
KINDS = {"grass": 18, "tallgrass": 3, "heather": 3, "fern": 3, "reeds": 2, "cattail": 1, "shrub": 3, "bramble": 2, "gorse": 2,
         "deadbush": 2, "stump": 3, "log": 3, "roots": 1}
GCOLS, GROWS = 4, 2
CHEAP = True              # 25 Nov, Luke's 10x triangle order: tufts are crossed cards of the clump cells, the rest low-poly (see below)


def gcell(c):
    """The UV rect of a ground atlas cell (1024 x 2048: cells 0-7 are 256 x 512 in the top half, 8-11 the 512 x 512 clump cells below)."""
    if c < 8:
        x0, y0, w, h = (c % 4) * 256, (c // 4) * 512, 256, 512
    else:
        x0, y0, w, h = ((c - 8) % 2) * 512, 1024 + ((c - 8) // 2) * 512, 512, 512
    pad = 1.5
    return ((x0 + pad) / 1024.0, 1.0 - (y0 + h - pad) / 2048.0, (x0 + w - pad) / 1024.0, 1.0 - (y0 + pad) / 2048.0)


BLADE = gcell(4)
ASHBLADE = gcell(7)
TEXK = 1.0 / 0.6          # the blade cell is ~0.6 grey: a vertex colour of c reads as c x 0.6


def blade(mb, rng, root, height, width, colr, *, lean=0.35, curl=0.25, twist=0.4, segs=4, cell=BLADE, phase=None,
          glow=0.0, hue=0.0, tip=(0.55, 0.45, 0.22), tipk=0.5, centre=None, az=None):
    """One blade from `root`: leans out by `lean` (fraction of height at the tip), curls over by `curl`."""
    az = rng.uniform(0, 2 * math.pi) if az is None else az
    out = V((math.cos(az), math.sin(az), 0))
    sd0 = V((-out.y, out.x, 0))
    ph = rng.random() if phase is None else phase
    u0, v0, u1, v1 = cell
    c = centre if centre is not None else root
    rows = []
    for s in range(segs + 1):
        t = s / segs
        p = root + out * (lean * height * t * t + curl * height * t ** 3) + V((0, 0, height * (t - curl * 0.6 * t ** 3)))
        tw = twist * t
        sd = sd0 * math.cos(tw) + V((0, 0, 1)).cross(sd0) * math.sin(tw)
        w = width * (1.0 - t ** 1.4) * (0.6 + 0.4 * math.sin(math.pi * min(1.0, t + 0.3)))
        w = max(w, width * 0.04)
        rows.append([(p - sd * w * 0.5, (u0, F.lerp(v0, v1, t)), t), (p + sd * w * 0.5, (u1, F.lerp(v0, v1, t)), t)])
    for s in range(segs):
        q = [rows[s][0], rows[s][1], rows[s + 1][1], rows[s + 1][0]]
        idx = [mb.vert(x[0]) for x in q]
        uvs = [x[1] for x in q]
        w = [(x[2], ph) for x in q]
        c0 = [(F.lerp(0.25, 1.0, x[2] ** 0.7), F.smooth(0.5, 1.0, x[2]) * tipk, glow, hue) for x in q]
        nrm = []
        for x in q:
            radial = V((x[0].x - c.x, x[0].y - c.y, 0))
            radial = radial.normalized() if radial.length > 1e-4 else out
            nrm.append((radial * 0.55 + V((0, 0, 1))).normalized())
        cols = [F.mixc(colr, tip, F.smooth(0.55, 1.0, x[2]) * tipk) for x in q]
        mb.face(idx, uvs, w, c0, cols, nrm)


# The grass's own LOD (flora_grass.gdshader lod_swap, flora_emit.gd): the near clump spreads fewer blades wider; the far clump
# (<id>_far, past ~18 m) is a handful of broad blades in two rows. Set by build().
LOD = {"n": 1.0, "w": 1.0, "segs": 0, "spread": 1.0, "far": False}


def grass_clump(mb, rng, n, hrange, wrange, cols, *, spread=0.25, lean=(0.15, 0.45), curl=(0.05, 0.35), cell=BLADE,
                glow_p=0.0, hue=0.0, tip=(0.55, 0.45, 0.22), tipk=0.5, segs=4, tussock=0.0):
    n = max(4, int(round(n * LOD["n"])))
    wrange = (wrange[0] * LOD["w"], wrange[1] * LOD["w"])
    spread *= LOD["spread"]
    segs = LOD["segs"] or segs
    for i in range(n):
        r = spread * math.sqrt(rng.random())
        a = rng.uniform(0, 2 * math.pi)
        root = V((math.cos(a) * r, math.sin(a) * r, -0.04))
        h = rng.uniform(*hrange) * (1.0 - 0.35 * r / max(spread, 1e-3))
        az = a + rng.uniform(-0.6, 0.6) if tussock == 0 else a + rng.uniform(-0.2, 0.2)
        g = 1.0 if rng.random() < glow_p else 0.0
        col = F.hcol(F.mixc(rng.choice(cols), rng.choice(cols), rng.random()), rng.uniform(0.8, 1.15) * TEXK)
        blade(mb, rng, root, h, rng.uniform(*wrange), col, lean=rng.uniform(*lean) + tussock, curl=rng.uniform(*curl),
              twist=rng.uniform(-0.6, 0.6), segs=segs, cell=cell, glow=g, hue=hue, tip=F.hcol(tip, TEXK), tipk=tipk,
              centre=V((0, 0, 0)), az=az)


# --- 26 Nov (the 144 fps order): the grass as solid blades ------------------------------------------------------------------
# Today's tuft is 4 crossed cards of a clump cell (a painted bunch of ~30 blades, 70 % empty texels, flora_grass.gdshader discards
# them): on a tile-based GPU a discard switches hidden-surface removal off for the whole draw, so every layer of grass behind
# another is shaded (1.0 ms of 2.1 at Fallowmere, native 1440 Cinematic). Here a clump is real blades: each a tapering strip
# (root pair of vertices, one more pair part-way, a point at the tip), opaque, on the blade cell (a grey ramp, the biome's colour
# on the vertices), so the shader (flora_blades.gdshader) never discards.
BLADES = {"near": 10, "far": 4}            # blades a clump of the near / far mesh


def blade_solid(mb, rng, root, height, width, colr, *, lean=0.2, curl=0.2, twist=0.3, rows=(0.0, 0.5), cell=BLADE, phase=None,
                glow=0.0, hue=0.0, tip=(0.55, 0.45, 0.22), tipk=0.4, centre=None, az=None):
    """One opaque blade from `root`: rows of vertex pairs at the t's in `rows` (the first is the root), a single vertex at t = 1."""
    az = rng.uniform(0, 2 * math.pi) if az is None else az
    out = V((math.cos(az), math.sin(az), 0))
    sd0 = V((-out.y, out.x, 0))
    ph = rng.random() if phase is None else phase
    u0, v0, u1, v1 = cell
    c = centre if centre is not None else root
    verts = []
    for t in list(rows) + [1.0]:
        p = root + out * (lean * height * t * t + curl * height * t ** 3) + V((0, 0, height * (t - curl * 0.6 * t ** 3)))
        tw = twist * t
        sd = sd0 * math.cos(tw) + V((0, 0, 1)).cross(sd0) * math.sin(tw)
        uv_v = F.lerp(v0, v1, t)
        radial = V((p.x - c.x, p.y - c.y, 0))
        radial = radial.normalized() if radial.length > 1e-4 else out
        nrm = (radial * 0.55 + V((0, 0, 1))).normalized()
        data = ((t, ph), (F.lerp(0.25, 1.0, t ** 0.7), F.smooth(0.5, 1.0, t) * tipk, glow, hue),
                F.hcol(F.mixc(colr, tip, F.smooth(0.55, 1.0, t) * tipk * 0.6), 0.45 + 0.55 * F.smooth(0.0, 0.5, t)), nrm)   # (the painted clump's roots were dark: x0.45 at the root)
        if t < 1.0:
            w = width * (1.0 - t ** 2.2)
            verts.append([(mb.vert(p - sd * w * 0.5), (u0, uv_v)) + data, (mb.vert(p + sd * w * 0.5), (u1, uv_v)) + data])
        else:
            verts.append([(mb.vert(p), ((u0 + u1) * 0.5, uv_v)) + data])
    for s in range(len(verts) - 1):
        a, b = verts[s], verts[s + 1]
        q = [a[0], a[1], b[1], b[0]] if len(b) == 2 else [a[0], a[1], b[0]]
        mb.face([x[0] for x in q], [x[1] for x in q], [x[2] for x in q], [x[3] for x in q], [x[4] for x in q], [x[5] for x in q])


def tuft_blades(mb, rng, size, cols, *, far=False, width=1.1, spread=0.1, lean=0.14, bend=0.10, tip=(0.55, 0.45, 0.22), tipk=0.35,
                glow=0.0, gain=1.15, alt=None, bcell=BLADE, n=None, hue=0.0):
    """A clump of real blades (`tuft`'s arguments: the same size, colours, spread, tips, glow and alt palette). The near mesh's blades are
    two-row strips, the far mesh's a single triangle each and wider (nothing past ~18 m shows a curve)."""
    n = n or (BLADES["far"] if far else BLADES["near"])
    reach = max(spread * 1.5, size * 0.32)               # the roots over the clump's heart, like the painted bunch's width
    rows = (0.0,) if far else (0.0, 0.5)
    for i in range(n):
        r = reach * math.sqrt((i + rng.random() * 0.8) / n)
        a = rng.uniform(0, 2 * math.pi)
        root = V((math.cos(a) * r, math.sin(a) * r, -0.03))
        h = size * rng.uniform(0.45, 1.0) * (1.0 - 0.3 * r / reach)
        pal = alt[0] if (alt is not None and i >= n - max(1, int(round(n * alt[1])))) else cols
        colr = F.hcol(F.mixc(rng.choice(pal), rng.choice(pal), rng.random()), rng.uniform(0.7, 1.2) * TEXK * gain)
        w = size * rng.uniform(0.18, 0.27) * width * (2.0 if far else 1.0)
        blade_solid(mb, rng, root, h, w, colr, lean=rng.uniform(0.1, 0.45) + bend * 0.8, curl=rng.uniform(0.1, 0.4), twist=rng.uniform(-0.5, 0.5),
                    rows=rows, cell=bcell, glow=glow, hue=hue, tip=F.hcol(tip, TEXK), tipk=tipk, centre=V((0, 0, 0)),
                    az=a + rng.uniform(-0.5, 0.5))


SEED_HULLS = {}


def seed_hull(cell):
    """The seed-head cell's opaque hull (alpha_hull of the ground atlas), measured once."""
    if cell not in SEED_HULLS:
        x0, y0, w, h = (cell % 4) * 256, (cell // 4) * 512, 256, 512
        SEED_HULLS[cell] = F.alpha_hull(os.path.join(F.TEX, "flora_ground_albedo.png"), x0, y0, w, h, nmax=8)
    return SEED_HULLS[cell]


TOP_EMPTY = {8: 0.23, 9: 0.31, 10: 0.29, 11: 0.08}      # share of a clump cell, from its top, with no blade in it (less a margin)


def tuft(mb, rng, cell, size, cols, *, n=4, width=1.1, spread=0.1, segs=2, lean=0.14, bend=0.10, tip=(0.55, 0.45, 0.22), tipk=0.35,
         glow=0.0, hue=0.0, gain=1.15, alt=None):
    """A clump as crossed cards (25 Nov, the 10x triangle order): `n` cards of a clump cell (a whole tuft of blades drawn into the
    ground atlas, flora_cards.py clump_tex), fanned round the clump's heart `spread` m out, each leaning outward a little and
    bending over, `segs` rows (2 tris a row). UV2.x = the wind's stiffness gradient up the card (0 at the root), UV2.y the card's
    phase, CUSTOM0 as the blades' (occlusion up the clump, tip share, glow, hue). `alt` = (cols, share of the cards): a second colour."""
    rect = gcell(cell)
    u0, v0, u1, v1 = rect
    # 26 Nov (the 144 fps order): the clump cells' blades stop short of the top of the cell (alpha above TOP_EMPTY[cell] of the
    # cell is empty: measured on flora_ground_albedo.png), so a card ends there; every row keeps the t it had (positions, UVs, wind
    # weight, occlusion), only the rows above the last blade are gone (fewer empty texels per card, no change to what is drawn)
    tmax = 1.0 - TOP_EMPTY.get(cell, 0.0)
    az0 = rng.uniform(0, math.pi)
    for k in range(n):
        az = az0 + math.pi * k / n * (1.0 if n > 2 else 1.0) + rng.uniform(-0.12, 0.12)
        side = V((math.cos(az), math.sin(az), 0))
        outn = V((-side.y, side.x, 0)) * (1.0 if k % 2 == 0 else -1.0)
        up = (V((0, 0, 1)) * math.cos(lean) + outn * math.sin(lean)).normalized()
        base = outn * spread * rng.uniform(0.3, 1.0) + V((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * spread * 0.3 + V((0, 0, -0.03))
        sz = size * rng.uniform(0.86, 1.1)
        wd = sz * width * rng.uniform(0.9, 1.1)
        ph = rng.random()
        pal = alt[0] if (alt is not None and k >= n - max(1, int(round(n * alt[1])))) else cols
        colr = F.hcol(F.mixc(rng.choice(pal), rng.choice(pal), rng.random()), rng.uniform(0.85, 1.15) * TEXK * gain)
        flip = rng.random() < 0.5
        a0, a1 = (u1, u0) if flip else (u0, u1)
        rows = []
        for r in range(segs + 1):
            t = r / segs * tmax
            c = base + up * (sz * t) + outn * (bend * sz * t * t)
            rows.append([(c - side * wd * 0.5, (a0, F.lerp(v0, v1, t)), t), (c + side * wd * 0.5, (a1, F.lerp(v0, v1, t)), t)])
        for r in range(segs):
            q = [rows[r][0], rows[r][1], rows[r + 1][1], rows[r + 1][0]]
            idx = [mb.vert(x[0]) for x in q]
            nrm = []
            for x in q:
                rad = V((x[0].x, x[0].y, 0))
                rad = rad.normalized() if rad.length > 1e-4 else outn
                nrm.append((rad * 0.5 + V((0, 0, 1))).normalized())
            mb.face(idx, [x[1] for x in q], [(x[2], ph) for x in q],
                    [(F.lerp(0.25, 1.0, x[2] ** 0.7), F.smooth(0.5, 1.0, x[2]) * tipk, glow, hue) for x in q],
                    [F.mixc(colr, F.hcol(tip, TEXK), F.smooth(0.55, 1.0, x[2]) * tipk * 0.6) for x in q], nrm)


def stalk_cards(mb, rng, n, hrange, cell, size, cols, *, spread=0.2, glow=0.0, hue=0.0, width=0.5):
    """Seed heads / sprays on thin stalks: a crossed pair of cards at the top of a stalk blade."""
    if LOD["far"]:
        return
    rect = gcell(cell)
    for i in range(n):
        r = spread * math.sqrt(rng.random())
        a = rng.uniform(0, 2 * math.pi)
        root = V((math.cos(a) * r, math.sin(a) * r, -0.03))
        h = rng.uniform(*hrange)
        lean = V((math.cos(a), math.sin(a), 0)) * rng.uniform(0.05, 0.2) * h
        top = root + lean + V((0, 0, h))
        col = F.hcol(rng.choice(cols), TEXK)
        blade(mb, rng, root, h, 0.008, F.hcol((0.12, 0.1, 0.05), TEXK), lean=0.15, curl=0.02, twist=0.0, segs=1 if CHEAP else 3, az=a, centre=V((0, 0, 0)))
        ph = rng.random()
        up = (lean.normalized() * 0.3 + V((0, 0, 1))).normalized() if lean.length > 1e-4 else V((0, 0, 1))
        c0 = len(mb.c0)
        hull = seed_hull(cell)                  # (26 Nov: the head's cards are cut to their opaque texels' hull, 8 corners)
        for k in range(2):
            sd = V((math.cos(a + k * 1.57 + 0.4), math.sin(a + k * 1.57 + 0.4), 0))
            F.card(mb, top - up * size * 0.25, up, sd, size, rect, bend=0.1, segs=1 if CHEAP else 2, sway=(0.95, ph), flutter_phase=ph,
                   occl=1.0, normal_fn=lambda p: V((0, 0, 1)), tint=(1.0, 1.0, 1.0), width=width, held=0.0, hull=hull)
        # (card corners carry CUSTOM0 = (flutter, phase, occl, leaf): turn into the ground layout (occl, tip, glow, hue))
        for j in range(c0, len(mb.c0)):
            fl, fph, oc, lf = mb.c0[j]
            mb.c0[j] = (1.0, 0.0, glow, hue)
            mb.col[j] = col
            mb.w[j] = (min(1.0, 0.75 + 0.25 * fl), ph)


def frond_rosette(mb, rng, n, cell, length, cols, rise=(0.9, 1.4), droop=0.3):
    """Fern / bracken fronds: bent strips (2 x 6 quads) on the frond cell, arching up and out from the crown."""
    u0, v0, u1, v1 = gcell(cell)
    az = rng.uniform(0, 6.28)
    for f in range(n):
        az += 2 * math.pi / n * rng.uniform(0.7, 1.3)
        d = V((math.cos(az), math.sin(az), 0))
        sd = d.cross(V((0, 0, 1)))
        L = length * rng.uniform(0.8, 1.2)
        rs = rng.uniform(*rise)
        ph = rng.random()
        col = F.hcol(rng.choice(cols), rng.uniform(0.85, 1.15) * TEXK)
        segs = 2 if CHEAP else 6
        rows = []
        for s in range(segs + 1):
            t = s / segs
            p = d * L * t * 0.85 + V((0, 0, math.sin(t * math.pi * 0.8) * L * rs * 0.55 - t * t * L * droop - 0.03))
            tw = sd.normalized() * math.cos(math.sin(t * math.pi) * 0.25) + V((0, 0, 1)) * math.sin(math.sin(t * math.pi) * 0.25)
            w = L * 0.5 * 0.5
            rows.append([(p - tw * w, (u0, F.lerp(v0, v1, t)), t, p), (p + tw * w, (u1, F.lerp(v0, v1, t)), t, p)])
        for s in range(segs):
            q = [rows[s][0], rows[s][1], rows[s + 1][1], rows[s + 1][0]]
            idx = [mb.vert(x[0]) for x in q]
            nrm = [((V((x[0].x, x[0].y, 0)).normalized() if V((x[0].x, x[0].y, 0)).length > 1e-4 else d) * 0.35 + V((0, 0, 1))).normalized() for x in q]
            mb.face(idx, [x[1] for x in q], [(x[2], ph) for x in q], [(F.lerp(0.35, 1.0, x[2]), 0.0, 0.0, 0.0) for x in q],
                    [col] * 4, nrm)


def dome_cards(mb, rng, n, cell_rect, rad, sizes, *, tint_cols, leafmode=True, glow=0.0, low=0.05, singles=False):
    """Cards over a half-ellipsoid (heather, bushes): crossed pairs, normals out of the dome."""
    c = V((0, 0, rad.z * 0.2))

    def nfn(p):
        q = V(((p.x - c.x) / rad.x, (p.y - c.y) / rad.y, (p.z - c.z) / rad.z))
        return (q.normalized() + V((0, 0, 0.4))).normalized() if q.length > 1e-4 else V((0, 0, 1))

    for k in range(n):
        a = rng.uniform(0, 2 * math.pi)
        e = rng.uniform(low, 1.2)
        dr = V((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
        p = c + V((dr.x * rad.x, dr.y * rad.y, dr.z * rad.z)) * rng.uniform(0.2, 0.62)
        p.z = max(p.z, -0.05)
        s = rng.uniform(*sizes)
        up = (dr * 0.6 + V((0, 0, 0.6))).normalized()
        side, s2 = F.ortho_frame(up)
        ph = rng.random()
        q = V(((p.x - c.x) / rad.x, (p.y - c.y) / rad.y, (p.z - c.z) / rad.z))
        occl = F.clamp(0.3 + 0.7 * min(q.length, 1.0))
        sway = (F.clamp(0.25 + 0.75 * p.z / max(rad.z * 1.2, 0.1)), ph)
        tint = F.hcol(rng.choice(tint_cols), rng.uniform(0.85, 1.12))
        for j in range(1 if singles else 2):
            ang = rng.uniform(0, math.pi) + j * math.pi / 2
            sd = (side * math.cos(ang) + s2 * math.sin(ang)).normalized()
            F.card(mb, p - up * s * 0.25, up, sd, s, cell_rect, bend=0.12, segs=1 if singles else 2, sway=sway, flutter_phase=(ph + 0.3 * j) % 1, occl=occl,
                   normal_fn=nfn, tint=tint, flip=rng.random() < 0.5, held=0.15,
                   hull=F.leaf_hull(cell_rect, 6) if (singles and leafmode) else None)       # (a bush's card: the leaf cell's hull, 26 Nov)
            if not leafmode:
                for i in range(len(mb.c0) - (4 if singles else 8), len(mb.c0)):
                    fl, fph, oc, lf = mb.c0[i]
                    mb.c0[i] = (oc, 0.0, glow, 0.0)
                    mb.w[i] = (sway[0] * (0.55 + 0.45 * fl), sway[1])


def stems(mb, rng, n, h, r0, spread=0.5, tint=(1, 1, 1), arch=0.0, npts=3, sides=3):
    for k in range(n):
        d = V((rng.uniform(-spread, spread), rng.uniform(-spread, spread), 1))
        if arch:
            a = rng.uniform(0, 6.28)
            pts = []
            # a cane arching out of the crown and back down inside its cover (it stopped at the dome's edge: canes standing out
            # past the leaves read as wire legs), curling sideways as it goes
            reach = h * rng.uniform(0.45, 0.7)
            side = V((-math.sin(a), math.cos(a), 0)) * rng.uniform(-0.25, 0.25)
            for j in range(14):
                t = j / 13
                pts.append((V((math.cos(a), math.sin(a), 0)) + side * t) * reach * t
                           + V((0, 0, math.sin(t * math.pi) ** 0.8 * h * arch * 0.85 - 0.12)))
        else:
            pts = F.path(rng, V((0, 0, -0.15)), d, h * 0.75, max(0.12, h * 0.15), 0.0, 0.35)
        ph = rng.random()
        if CHEAP:                                                   # a few points of the same path: 2-3 segments of a 3-sided stem
            keep = sorted({round(j * (len(pts) - 1) / (npts - 1)) for j in range(npts)})
            pts = [pts[j] for j in keep]
        F.sweep(mb, pts, [r0 * (1 - 0.7 * i / (len(pts) - 1)) for i in range(len(pts))], sides if CHEAP else (5 if arch else 4), tile=(0.6, 0.6),
                weight=lambda i, n_=len(pts): 0.6 * i / (n_ - 1), phase=ph, level=2, ao=lambda p, d_, i: F.clamp(0.5 + p.z * 0.6),
                moss=lambda p, d_, i: 0.0, tint=tint)


# --- the variants ----------------------------------------------------------------------------------------------------

def make(kind, v, rng):
    """-> (leaf/ground MB, its material kind 'ground' | 'leaf', stems MB or None, bark kind, height, spread)"""
    g = F.MB()
    st = None
    bark = "oak"
    if kind == "grass":
        # 25 Nov (Luke's 10x triangle order): a clump is 4 crossed cards of the clump cells (2 rows each: 16 triangles; the far clump 2 cards,
        # 4 triangles), where it was 16-48 blades of 3-5 rows (130-330 and 28-70 triangles); the same heights and spreads, the blades drawn
        # into the atlas (flora_cards.py clump_tex) and the biome's colours on the vertices
        b, k = BIOMES[v // 3], v % 3
        far = LOD["far"]
        nc, sg, wk = (2, 1, 1.5) if far else (4, 2, 1.0)
        if b == "meadow":
            tuft_blades(g, rng, 0.62 if k != 1 else 0.45, [(0.035, 0.09, 0.03), (0.03, 0.08, 0.045), (0.06, 0.095, 0.025)], far=far,
                 width=1.15, spread=0.16, tipk=0.35)
            if k == 2:
                stalk_cards(g, rng, 1, (0.55, 0.8), 5, 0.22, [(0.28, 0.2, 0.07), (0.25, 0.16, 0.08)])
            h = 0.65
        elif b == "heath":
            tuft_blades(g, rng, 0.42, [(0.1, 0.085, 0.03), (0.07, 0.08, 0.03), (0.13, 0.09, 0.035)], far=far, width=1.1, spread=0.12,
                 tip=(0.3, 0.2, 0.07), tipk=0.8, bend=0.18)
            if k == 1:
                stalk_cards(g, rng, 1, (0.35, 0.5), 5, 0.16, [(0.3, 0.2, 0.06)])
            h = 0.45
        elif b == "fen":
            tuft_blades(g, rng, 0.85, [(0.02, 0.07, 0.06), (0.03, 0.08, 0.05), (0.025, 0.065, 0.07)], far=far, width=0.95, spread=0.1,
                 lean=0.2, bend=0.2, tip=(0.12, 0.13, 0.07), tipk=0.4)
            if k == 2:
                stalk_cards(g, rng, 1, (0.5, 0.75), 6, 0.2, [(0.1, 0.075, 0.035)], glow=1.0, hue=1.0)
            h = 0.85
        elif b == "ash":
            tuft_blades(g, rng, 0.34, [(0.035, 0.03, 0.028), (0.05, 0.045, 0.04)], far=far, width=1.2, spread=0.14, tip=(0.05, 0.03, 0.02),
                 tipk=0.3, glow=0.55, bcell=ASHBLADE, alt=([(0.16, 0.07, 0.02), (0.12, 0.05, 0.02)], 0.5) if k == 2 else None)
            h = 0.35
        elif b == "oldforest":
            tuft_blades(g, rng, 0.52, [(0.012, 0.05, 0.035), (0.018, 0.06, 0.03), (0.015, 0.045, 0.045)], far=far, width=1.1, spread=0.14,
                 lean=0.2, bend=0.25, tip=(0.04, 0.08, 0.06), tipk=0.3)
            h = 0.5
        else:   # crag: a tight tussock of fine silver blades with straw tips
            tuft_blades(g, rng, 0.5, [(0.07, 0.09, 0.08), (0.06, 0.08, 0.085), (0.09, 0.095, 0.07)], far=far, width=0.8, spread=0.05,
                 lean=0.08, bend=0.15, tip=(0.3, 0.26, 0.15), tipk=0.7)
            if k == 2:
                stalk_cards(g, rng, 1, (0.45, 0.6), 5, 0.16, [(0.26, 0.22, 0.12)])
            h = 0.5
        return g, "ground", None, bark, h, 0.45
    if kind == "tallgrass":
        cols = [[(0.045, 0.09, 0.03), (0.06, 0.1, 0.03)], [(0.13, 0.1, 0.035), (0.1, 0.085, 0.03)], [(0.025, 0.075, 0.06), (0.03, 0.07, 0.05)]][v]
        tuft(g, rng, 11, 1.25, cols, n=4, segs=2, width=0.95, spread=0.22, lean=0.12, bend=0.2, tip=(0.3, 0.22, 0.08), tipk=0.6)
        stalk_cards(g, rng, 3, (1.0, 1.4), 5 if v < 2 else 6, 0.26, [(0.28, 0.2, 0.07)] if v < 2 else [(0.1, 0.075, 0.035)],
                    spread=0.4, glow=1.0 if v == 2 else 0.0, hue=1.0)
        return g, "ground", None, bark, 1.3, 0.8
    if kind == "heather":
        cell = 2 if v != 1 else 3
        dome_cards(g, rng, 6 + v, gcell(cell), V((0.5, 0.5, 0.42)), (0.42, 0.62),
                   tint_cols=[(1.0, 1.0, 1.0), (0.85, 0.9, 1.0), (1.1, 0.95, 1.05)], leafmode=False, singles=True)
        if v == 2:
            tuft(g, rng, 9, 0.38, [(0.1, 0.085, 0.03)], n=2, segs=1, width=1.2, spread=0.3, tipk=0.8, tip=(0.3, 0.2, 0.07))
        return g, "ground", None, bark, 0.5, 0.6
    if kind == "fern":
        if v == 1:
            frond_rosette(g, rng, 4, 1, 1.15, [(1.0, 1.0, 1.0), (1.1, 0.9, 0.8)], rise=(0.8, 1.2), droop=0.35)
            return g, "ground", None, bark, 1.0, 1.0
        frond_rosette(g, rng, 4 + v // 2, 0, 1.0 if v == 0 else 1.3, [(1.0, 1.0, 1.0), (0.85, 1.0, 1.05), (1.05, 1.0, 0.85)],
                      rise=(1.0, 1.45), droop=0.3)
        return g, "ground", None, bark, 1.0 if v == 0 else 1.35, 1.0
    if kind == "reeds":
        tuft(g, rng, 11, 2.0, [(0.06, 0.08, 0.035), (0.08, 0.085, 0.035), (0.05, 0.07, 0.04)], n=4, segs=2, width=0.62, spread=0.3,
             lean=0.06, bend=0.12, tip=(0.22, 0.17, 0.08), tipk=0.6)
        stalk_cards(g, rng, 2, (1.8, 2.3), 6, 0.3, [(0.12, 0.08, 0.04)], spread=0.3)
        return g, "ground", None, bark, 2.1, 0.7
    if kind == "cattail":
        tuft(g, rng, 11, 1.7, [(0.05, 0.08, 0.035)], n=3, segs=2, width=0.5, spread=0.25, lean=0.06, bend=0.1, tipk=0.4)
        for k in range(2):
            a = rng.uniform(0, 6.28)
            root = V((math.cos(a), math.sin(a), 0)) * rng.uniform(0.05, 0.25)
            hh = rng.uniform(1.4, 1.9)
            blade(g, rng, root, hh, 0.012, F.hcol((0.08, 0.08, 0.035), TEXK), lean=0.05, curl=0.0, twist=0.0, segs=1, az=a)
            # the brown head: a 3-sided spindle on the blade cell's middle (its colour from the vertices)
            ph = g.w[-1][1]
            top = root + V((math.cos(a), math.sin(a), 0)) * 0.05 * hh + V((0, 0, hh - 0.35))
            sub = F.MB()
            F.sweep(sub, [top + V((0, 0, z)) for z in (0.0, 0.14, 0.28)], [0.012, 0.032, 0.008], 3,
                    tile=(0.05, 0.6), weight=lambda i: 0.95, phase=ph, level=0, tint=F.hcol((0.11, 0.06, 0.03), TEXK))
            cr = BLADE
            for i in range(len(sub.uv)):
                sub.uv[i] = ((cr[0] + cr[2]) * 0.5, (cr[1] + cr[3]) * 0.5)
                sub.c0[i] = (0.85, 0.0, 0.0, 0.0)
            g.merge(sub)
        return g, "ground", None, bark, 1.9, 0.6
    # the wood on the ground (easy models, 25 Nov): stumps, fallen logs and exposed roots, bark sweeps with the moss channel on their
    # up faces, no sway (weight 0: the wind leaves dead wood alone); META's z is the collision radius (FloraAssets reads it for these)
    if kind in ("stump", "log", "roots"):
        st = F.MB()
        bark = "oak" if v == 0 else "dead"
        mossf = lambda p, d_, i: F.clamp((d_.z - 0.2) * 1.4) * 0.8
        aof = lambda p, d_, i: F.clamp(0.55 + p.z * 0.5)
        if kind == "stump":
            r = rng.uniform(0.35, 0.6)
            hh = rng.uniform(0.5, 1.1)
            pts = [V((0, 0, z)) for z in (-0.5, 0.15, hh)]
            rad = [r * 1.35, r * 1.1, r * 0.9]
            n = len(pts)
            F.sweep(st, pts, rad, 8, tile=(1.2, 1.2), cap=True, ao=aof, moss=mossf,
                    prof=lambda k, a, d_: 1.0 + 0.16 * (1 - k / (n - 1)) * max(0.0, math.cos(6 * a)) + 0.04 * math.sin(a * 3 + v) + (0.07 if k == n - 1 and math.sin(a * 5) > 0.4 else 0.0))
            for q in range(3):                                              # buttress roots, going down into the ground
                a = rng.uniform(0, 6.28)
                dv = V((math.cos(a), math.sin(a), 0))
                length = rng.uniform(r * 1.4, r * 2.4)
                rp = [dv * (r * 0.8 + length * t) + V((0, 0, 0.32 * (1 - t) ** 1.5 - 0.3 * t)) + V((-dv.y, dv.x, 0)) * math.sin(t * 5 + a) * 0.08
                      for t in (0.0, 1.0)]
                F.sweep(st, rp, [r * 0.34, r * 0.07], 3, tile=(0.9, 0.9), ao=aof, moss=mossf)
            return g, "ground", st, bark, hh, (r * 2.0, r)
        if kind == "log":
            length = rng.uniform(4.0, 7.0)
            r = rng.uniform(0.3, 0.5)
            pts = [V((-length * 0.5 + length * t, math.sin(t * 3.0 + v) * 0.15, r * 1.0 + math.sin(t * math.pi) * 0.06)) for t in [j / 3 for j in range(4)]]
            rad = [r * (1.0 - 0.25 * j / 3) for j in range(4)]
            F.sweep(st, pts, rad, 6, tile=(1.4, 1.4), cap=True, ao=aof, moss=mossf,
                    prof=lambda k, a, d_: 1.0 + 0.07 * math.sin(a * 4 + k * 1.7 + v) + 0.04 * math.sin(a * 9 + k))
            F.sweep(st, [pts[0], pts[0] + (pts[0] - pts[1]).normalized() * 0.01], [rad[0], rad[0]], 6, tile=(1.4, 1.4), cap=True, ao=aof, moss=mossf)
            for k in range(1):                                              # a broken branch stub
                t = rng.uniform(0.2, 0.85)
                q = F.at(pts, t)[0]
                dv = V((rng.uniform(-0.3, 0.3), (1.0 if k % 2 == 0 else -1.0), rng.uniform(0.3, 1.0))).normalized()
                bp = [q, q + dv * rng.uniform(0.4, 1.0)]
                F.sweep(st, bp, [r * 0.25, r * 0.12], 3, tile=(0.8, 0.8), cap=True, ao=aof, moss=mossf)
            return g, "ground", st, bark, r * 1.1, (length * 0.5, r)
        for k in range(3):                                                  # roots: three exposed arching roots
            a = rng.uniform(0, 6.28)
            dv = V((math.cos(a), math.sin(a), 0))
            length = rng.uniform(2.0, 3.5)
            rp = [dv * length * (t - 0.5) + V((0, 0, math.sin(t * math.pi) * 0.35 - 0.2)) + V((-dv.y, dv.x, 0)) * math.sin(t * 5.0 + a) * 0.3
                  for t in (0.0, 0.5, 1.0)]
            F.sweep(st, rp, [0.16, 0.11, 0.06], 4, tile=(0.8, 0.8), cap=True, ao=aof, moss=mossf)
        return g, "ground", st, "oak", 0.5, (1.5, 0.0)
    # bushes: stems and leaf-atlas cards (25 Nov: 2-3 point 3-sided stems and single cards of 2 triangles, a half to a tenth of what they were)
    st = F.MB()
    if kind == "shrub":
        h = rng.uniform(1.1, 1.7)
        stems(st, rng, 3, h, 0.04, npts=3)
        dome_cards(g, rng, 8, F.cell_rect([10, 6, 0][v]), V((h * 0.85, h * 0.85, h)), (1.0, 1.4),
                   tint_cols=[(0.85, 1.05, 0.9), (0.75, 1.0, 1.0), (1.0, 1.0, 0.85)], low=0.1, singles=True)
        return g, "leaf", st, "oak", h, h
    if kind == "bramble":
        h = rng.uniform(0.9, 1.3)
        w = rng.uniform(1.5, 2.2)
        stems(st, rng, 6, w, 0.024, arch=h * 1.1 / w, tint=(1.3, 0.55, 0.75), npts=4)
        dome_cards(g, rng, 8, F.cell_rect(11), V((w, w, h)), (1.0, 1.45), tint_cols=[(1, 1, 1), (0.9, 1.0, 0.95)], low=0.05, singles=True)
        return g, "leaf", st, "oak", h, w
    if kind == "gorse":
        h = rng.uniform(0.8, 1.2)
        stems(st, rng, 3, h, 0.035, npts=3)
        dome_cards(g, rng, 6, F.cell_rect(12), V((h * 1.1, h * 1.1, h)), (0.9, 1.25), tint_cols=[(1, 1, 1), (0.95, 1.05, 0.9)], low=0.05, singles=True)
        return g, "leaf", st, "oak", h, h * 1.1
    if kind == "deadbush":
        h = rng.uniform(0.9, 1.4)
        stems(st, rng, 2, h, 0.035, tint=(0.6, 0.58, 0.56), npts=3)
        dome_cards(g, rng, 6, F.cell_rect(8), V((h * 0.9, h * 0.9, h)), (1.0, 1.5), tint_cols=[(0.55, 0.52, 0.5), (0.7, 0.66, 0.6)], low=0.1, singles=True)
        return g, "leaf", st, "dead", h, h
    raise SystemExit("unknown kind " + kind)


def build(kind):
    F.reset()
    mats = {"ground": F.card_material("flora_ground", "flora_ground", glow=(1.0, 0.45, 0.12)),
            "blades": F.card_material("flora_blades", "flora_ground", glow=(1.0, 0.45, 0.12)),       # the grass's solid blades (flora_blades.gdshader)
            "leaf": F.card_material("flora_leaf", "flora_leaf", glow=(0.45, 1.0, 0.85))}
    objs = []
    stats = {}
    for v in range(KINDS[kind]):
        tid = "%s_%d" % (kind, v)
        rng = random.Random(F_hash(tid))
        if kind == "grass":
            LOD.update({"n": 1.0, "w": 1.55, "segs": 3, "spread": 1.45, "far": False})
        g, mk, st, bark, h, spread = make(kind, v, rng)
        if kind == "grass":
            mk = "blades"
        if g.f:
            objs.append(g.build(tid + "_leaf", mats[mk]))
        stats[tid] = g.tris()
        if kind == "grass":
            spread *= LOD["spread"]
            LOD.update({"n": 0.3, "w": 3.0, "segs": 2, "spread": 1.45, "far": True})
            gf = make(kind, v, random.Random(F_hash(tid)))[0]
            objs.append(gf.build(tid + "_far", mats["blades"]))
            stats[tid] = (g.tris(), gf.tris())
            LOD.update({"n": 1.0, "w": 1.0, "segs": 0, "spread": 1.0, "far": False})
        if st is not None and st.f:
            ob = st.build(tid + "_bark", F.bark_material(bark))
            for p in ob.data.polygons:
                p.use_smooth = True
            objs.append(ob)
            stats[tid] = (g.tris(), st.tris())
        rcol = 1.0
        if isinstance(spread, tuple):                                       # the wood: (spread, collision radius)
            spread, rcol = spread
        objs.append(F.empty(tid + "_META", V((0, 0, 0)), scale=(spread, h, rcol if kind in ("stump", "log", "roots") else 1.0)))
    F.export_glb(os.path.join(F.MODELS, "ground_%s.glb" % kind), objs)
    print("FLORA ground", kind, stats)
    F.save_blend(os.path.join(F.BLEND, "ground_%s.blend" % kind))


def F_hash(s):
    h = 2166136261
    for ch in s:
        h = ((h ^ ord(ch)) * 16777619) & 0xFFFFFFFF
    return h


def review(kind):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(F.BLEND, "ground_%s.blend" % kind))
    F.night_stage(True, (0.022, 0.026, 0.02))
    for o in bpy.data.objects:
        if o.name.endswith("_far"):
            o.hide_render = True                  # (the far clumps: the LOD strip shows them in the game)
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("RV_") and not o.name.endswith("_far")]
    # lay the variants out in a row, 1.6 m apart (bushes 3 m)
    ids = sorted({o.name.rsplit("_", 1)[0] for o in meshes}, key=lambda s: int(s.rsplit("_", 1)[1]))
    gap = 3.2 if kind in ("shrub", "bramble", "gorse", "deadbush") else (2.2 if kind in ("reeds", "cattail", "tallgrass", "fern") else 1.3)
    for i, tid in enumerate(ids):
        for o in meshes:
            if o.name.rsplit("_", 1)[0] == tid:
                o.location.x = (i - (len(ids) - 1) / 2) * gap if len(ids) <= 6 else ((i % 6) - 2.5) * gap
                o.location.y = 0 if len(ids) <= 6 else (i // 6) * gap * 1.2
    bpy.context.view_layer.update()
    F.render_views(meshes, os.path.join(F.REVIEW, "ground_%s_turn.png" % kind), [(-90, 12), (0, 20)], res=(640, 400), samples=32, lens=40, fill=0.95)
    lo, hi = F.bounds(meshes)
    tgt = V(((lo.x + hi.x) * 0.25, (lo.y + hi.y) * 0.5, (hi.z) * 0.35))
    F.closeup(os.path.join(F.REVIEW, "ground_%s_close.png" % kind), (tgt.x - 0.5, lo.y - 1.6, 0.9), tgt, res=(1280, 720), lens=35, samples=40)


if __name__ == "__main__":
    a = F.args()
    st = a.get("stage", "build")
    for kind in str(a.get("kind", "grass")).split(","):
        {"build": build, "review": review}[st](kind)
