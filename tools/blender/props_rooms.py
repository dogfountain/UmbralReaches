"""The rooms' missing props (core/world/interiors/room_props.gd CAT, "wanted, not made yet"; the assets audit ART-14, 30 Nov: 23 of
the catalogue's files did not exist, so beds, chests, pots, rugs and the rest were quiet gaps in every house, chapel and crypt).
room_props.gd picks each file up the day it lands, with no code change.

  UMBRAL_REDUCE=0 tools/blender/run.sh props_rooms.py -- [--only prop_stool,prop_bucket,...]
  (UMBRAL_REDUCE=0: these are authored at their budget, 100-900 triangles; the 10x hook collapsed the books, the chest's dome and the
  braids into shards, studio shots 30 Nov)

Same pipeline and measures as props_square.py / props_camp.py (loaded from there: metric box UVs per set, vertex tone, the game's
tiling PBR sets timber / iron / cloth / daub / stone / wax, a `-colonly` box). Godot metres, pivot at the base centre, y up. A
wall-mounted prop (herbs, cobweb: CAT `plus`) has its back plate at the origin and its front toward +z.

  prop_bed_straw       a plank bed on four legs, a straw tick, a blanket turned back, a bolster; 1.0 x 2.0 m
  prop_chest           an iron-bound chest with a domed lid, a hasp and lock plate; 0.9 x 0.6 x 0.55 m
  prop_stool           a three-legged milking stool, splayed legs; 0.45 m
  prop_cradle          a rocking cradle on two curved rockers, a hood, a blanket
  prop_pot_hearth      a three-legged iron cooking pot with a bail
  prop_crock_set       three glazed crocks (a tall one with a lid) and a jug
  prop_herb_bundle     a peg rail with four bundles of herbs hanging (wall)
  prop_rug_round       a round braided rug, 1.6 m
  prop_rug_long        a long woven runner, 0.9 x 2.4 m, striped, fringed
  prop_candlestick     an iron candlestick, a drip pan, a wax candle burned down
  prop_toy_horse       a wooden horse on four wheels with a pull string
  prop_letter          a folded letter with a wax seal, a second sheet under it
  prop_bookshelf       a tall case of four shelves of books, some leaning, a box
  prop_loom            a standing frame loom, its warp and a hand of woven cloth
  prop_spinning_wheel  a spinning wheel on a slanted bench, spokes, treadle, distaff
  prop_bucket          a staved bucket with two iron hoops and a rope handle
  prop_cupboard        a cupboard with two panelled doors and a plate shelf on top
  prop_cauldron        a big iron cauldron on three legs, a ladle
  prop_sarcophagus     a stone sarcophagus with a gabled lid and carved panels; 2.2 x 0.95 x 1.0 m
  prop_urn             a tall clay urn with two handles and a lid
  prop_censer          a standing iron censer: a tripod, a pierced bowl and lid
  prop_altar_cloth     an altar runner with a worked border and tassels (laid flat)
  prop_cobweb          a corner web (wall)
  hidden_find_mound    the hidden finds' payoffs (hidden_finds.gd): a dug heap of earth with a spade driven in, the pit at 0.22 m
  hidden_find_stump    a hollow stump, its mouth at 0.9 m, roots flaring
  hidden_find_ledge    a ledge of four stacked slabs to 1.22 m, mossed, fallen pieces round it
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
_src = open(os.path.join(HERE, "props_square.py")).read().rsplit("\nmain()", 1)[0]
exec(compile(_src, os.path.join(HERE, "props_square.py"), "exec"), globals())

STONE, WAX = 7, 8
KEY[STONE] = 'stone'
KEY[WAX] = 'wax'
TILE['stone'] = 2.0
TILE['wax'] = 2.0

LINEN = (0.74, 0.71, 0.64)
WOOL = (0.55, 0.36, 0.26)
STRAW = (0.78, 0.66, 0.42)
PAPER = (0.86, 0.82, 0.7)
GREEN = (0.42, 0.5, 0.3)
STONE_C = (0.6, 0.58, 0.55)


def beam(p, a, b, w, kind=WOOD, tone="mid", d2=None, jit=0.0, col=None):
    a, b = Vector(a), Vector(b)
    d = b - a
    R = Vector((0, 1, 0)).rotation_difference(d.normalized()).to_matrix()
    return box(p, (a + b) / 2, (w, d.length, d2 or w), R, kind=kind, tone=tone, jit=jit, col=col)


def ring_y(cx, cy, cz, r, n=12, rz=None, a0=0.0):
    return [V(cx + r * math.cos(a0 + math.tau * i / n), cy, cz + (rz or r) * math.sin(a0 + math.tau * i / n)) for i in range(n)]


def lathe(p, prof, col, kind, n=12, at=V(0, 0, 0), cap0=True, cap1=True):
    """A turned body: prof = [(radius, height)] bottom to top, around the y axis at `at`."""
    rings = [ring_y(at.x, at.y + h, at.z, max(r, 0.002), n) for r, h in prof]
    loft(p, rings, col, kind, True, cap0, cap1)


def torus_y(p, c, R, r, col, kind, n=16, m=6, rz=None, ry=None):
    """A ring lying flat (a hoop, a rim) round the y axis; `ry` its half height when it is flatter than round (a braid)."""
    rings = []
    for i in range(n + 1):
        a = math.tau * i / n
        ctr = V(c.x + R * math.cos(a), c.y, c.z + (rz or R) * math.sin(a))
        out = V(math.cos(a), 0, math.sin(a))
        rings.append([ctr + out * (r * math.cos(math.tau * j / m)) + V(0, (ry or r) * math.sin(math.tau * j / m), 0) for j in range(m)])
    loft(p, rings, col, kind, True, False, False)


def wheel_x(p, c, R, r, spokes, col, kind=WOOD, n=18):
    """An upright wheel in the y-z plane (axis along x): a rim and `spokes`."""
    rings = []
    for i in range(n + 1):
        a = math.tau * i / n
        ctr = c + V(0, R * math.sin(a), R * math.cos(a))
        out = V(0, math.sin(a), math.cos(a))
        rings.append([ctr + out * (r * math.cos(math.tau * j / 6)) + V(r * math.sin(math.tau * j / 6), 0, 0) for j in range(6)])
    loft(p, rings, col, kind, True, False, False)
    for k in range(spokes):
        a = math.tau * k / spokes
        beam(p, c, c + V(0, R * math.sin(a), R * math.cos(a)), r * 0.9, kind=kind, col=col)


# ---------------------------------------------------------------------------------------------------------
def build_bed():
    p = P(201)
    for sx in (-0.47, 0.47):
        for sz in (-0.95, 0.95):
            box(p, V(sx, 0.2, sz), (0.08, 0.4, 0.08), tone="dark")
    for sx in (-0.47, 0.47):
        box(p, V(sx, 0.3, 0), (0.06, 0.14, 1.98), tone="mid")
    for sz in (-0.97, 0.97):
        box(p, V(0, 0.3, sz), (1.0, 0.14, 0.05), tone="mid")
    box(p, V(0, 0.55, -0.98), (1.02, 0.5, 0.05), tone="dark", jit=0.004)                    # the headboard
    box(p, V(0, 0.82, -0.98), (1.06, 0.05, 0.08), tone="pale")
    for i in range(7):
        box(p, V(0, 0.38, -0.85 + i * 0.28), (0.9, 0.03, 0.2), tone="grey")                 # the slats
    box(p, V(0, 0.48, 0.02), (0.88, 0.16, 1.88), kind=CLOTH, col=STRAW, jit=0.012)           # the straw tick
    box(p, V(0, 0.575, 0.25), (0.9, 0.035, 1.35), kind=CLOTH, col=WOOL, jit=0.008)            # the blanket
    box(p, V(0, 0.6, -0.38), (0.9, 0.03, 0.18), kind=CLOTH, col=LINEN, jit=0.004)             # turned back
    rings = [ring_y(0, 0.0, 0, 0.1) for _ in range(2)]
    rings = [[V(x, 0.62 + 0.08 * math.sin(a), -0.75 + 0.1 * math.cos(a)) for a in [math.tau * i / 10 for i in range(10)]] for x in (-0.38, -0.3, 0.3, 0.38)]
    loft(p, rings, LINEN, CLOTH, True, True, True)                                           # the bolster
    return finish(p, "prop_bed_straw", (V(0, 0.35, 0), (1.04, 0.7, 2.0)))


def build_chest():
    p = P(202)
    W, D, H = 0.9, 0.58, 0.38
    box(p, V(0, H / 2, 0), (W, H, D), tone="mid", jit=0.004)
    # the domed lid: an arc lofted along x
    rings = []
    for x in (-W / 2, W / 2):
        rings.append([V(x, H + 0.16 * math.sin(math.pi * i / 8) - 0.0, -D / 2 + D * i / 8 * 1.0) for i in range(9)] + [V(x, H, D / 2), V(x, H, -D / 2)])
    loft(p, rings, (0.62, 0.5, 0.38), WOOD, False, True, True)
    for x in (-0.32, 0.0, 0.32):                                                             # the iron bands over the lid and down
        rings = [[V(x + dx, H + 0.005 + 0.165 * math.sin(math.pi * i / 8), -D / 2 - 0.006 + (D + 0.012) * i / 8) for i in range(9)] for dx in (-0.025, 0.025)]
        loft(p, rings, (0.4, 0.38, 0.36), IRON, False, False, False)
        box(p, V(x, H / 2, D / 2 + 0.006), (0.05, H, 0.012), kind=IRON)
        box(p, V(x, H / 2, -D / 2 - 0.006), (0.05, H, 0.012), kind=IRON)
    for sx in (-1, 1):
        box(p, V(sx * (W / 2 + 0.006), H / 2, 0), (0.012, H, 0.06), kind=IRON)
        box(p, V(sx * (W / 2 + 0.02), H * 0.62, 0), (0.02, 0.04, 0.16), kind=IRON)            # the handles
    box(p, V(0, H * 0.72, D / 2 + 0.014), (0.12, 0.14, 0.02), kind=IRON)                      # the lock plate
    box(p, V(0, H + 0.03, D / 2 + 0.02), (0.04, 0.12, 0.02), kind=IRON)                       # the hasp
    for sx in (-1, 1):
        for sz in (-1, 1):
            box(p, V(sx * (W / 2 - 0.05), 0.02, sz * (D / 2 - 0.05)), (0.1, 0.04, 0.1), tone="dark")
    return finish(p, "prop_chest", (V(0, 0.27, 0), (0.92, 0.55, 0.6)))


def build_stool():
    p = P(203)
    lathe(p, [(0.17, 0.4), (0.18, 0.42), (0.175, 0.45), (0.0, 0.452)], (0.7, 0.58, 0.44), WOOD, 14)
    for k in range(3):
        a = math.tau * k / 3 + 0.3
        beam(p, V(0.21 * math.cos(a), 0.0, 0.21 * math.sin(a)), V(0.09 * math.cos(a), 0.41, 0.09 * math.sin(a)), 0.035, tone="dark")
    return finish(p, "prop_stool", (V(0, 0.22, 0), (0.42, 0.45, 0.42)))


def build_cradle():
    p = P(204)
    W, L, H = 0.46, 0.95, 0.4
    for sx in (-1, 1):                                                                       # the rockers
        rings = [[V(sx * (W / 2 - 0.02) + dx, 0.04 + 0.08 * (1 - math.cos(math.pi * (i / 10 - 0.5))) * 0.0 + 0.06 * (2 * (i / 10) - 1) ** 2,
                    -L * 0.62 + L * 1.24 * i / 10) for i in range(11)] for dx in (-0.02, 0.02)]
        rings = [[q + V(0, dy, 0) for q in r] for r, dy in zip(rings, (0.0, 0.0))]
        for i in range(10):
            beam(p, rings[0][i] + V(0.02, 0, 0), rings[0][i + 1] + V(0.02, 0, 0), 0.04, d2=0.06, tone="dark")
    for sx in (-1, 1):
        box(p, V(sx * W / 2, 0.14 + H / 2, 0), (0.025, H, L), tone="mid", jit=0.003)
    for sz in (-1, 1):
        box(p, V(0, 0.14 + H / 2, sz * L / 2), (W, H, 0.025), tone="mid")
    box(p, V(0, 0.16, 0), (W, 0.025, L), tone="dark")
    for k in range(6):                                                                       # the hood: slats arching over the head end
        a = math.pi * k / 5
        beam(p, V(-W / 2 * math.cos(a), 0.14 + H + 0.18 * math.sin(a), -L / 2), V(-W / 2 * math.cos(a), 0.14 + H + 0.18 * math.sin(a) * 0.3, -L / 2 + 0.32), 0.03, tone="pale")
    box(p, V(0, 0.42, 0.08), (W - 0.06, 0.06, L - 0.2), kind=CLOTH, col=LINEN, jit=0.01)
    box(p, V(0, 0.46, 0.18), (W - 0.04, 0.03, 0.5), kind=CLOTH, col=WOOL, jit=0.01)
    return finish(p, "prop_cradle", (V(0, 0.3, 0), (0.5, 0.6, 1.1)))


def _pot(p, at, r, h, legs=True, bail=True):
    prof = [(0.0, 0.02), (r * 0.6, 0.0), (r * 0.92, h * 0.25), (r, h * 0.55), (r * 0.9, h * 0.9), (r * 0.94, h), (r * 0.86, h * 0.98), (r * 0.8, h * 0.6)]
    lathe(p, prof, (0.36, 0.34, 0.33), IRON, 14, at)
    if legs:
        for k in range(3):
            a = math.tau * k / 3
            beam(p, at + V(r * 0.55 * math.cos(a), 0.06, r * 0.55 * math.sin(a)), at + V(r * 0.75 * math.cos(a), -0.12, r * 0.75 * math.sin(a)), 0.03, kind=IRON)
    if bail:
        pts = [at + V(r * 0.95 * math.cos(math.pi * i / 8), h + r * 0.75 * math.sin(math.pi * i / 8), 0) for i in range(9)]
        for a, b in zip(pts, pts[1:]):
            beam(p, a, b, 0.014, kind=IRON)


def build_pot():
    p = P(205)
    _pot(p, V(0, 0.12, 0), 0.2, 0.26)
    return finish(p, "prop_pot_hearth", (V(0, 0.2, 0), (0.44, 0.4, 0.44)))


def build_crocks():
    p = P(206)
    glaze = [(0.62, 0.5, 0.36), (0.48, 0.36, 0.26), (0.7, 0.64, 0.52)]
    for (x, z, r, h, c) in ((-0.18, 0.02, 0.12, 0.34, 0), (0.1, -0.06, 0.09, 0.22, 1), (0.16, 0.14, 0.07, 0.16, 2)):
        lathe(p, [(0.0, 0.0), (r * 0.85, 0.0), (r, h * 0.35), (r * 0.95, h * 0.8), (r * 0.7, h), (r * 0.74, h * 1.04), (r * 0.6, h * 1.03), (0.0, h * 0.95)],
              glaze[c], CLAY, 12, V(x, 0, z))
    lathe(p, [(0.0, 0.0), (0.09, 0.0), (0.095, 0.015), (0.03, 0.03), (0.0, 0.06)], glaze[0], CLAY, 10, V(-0.18, 0.355, 0.02))      # the lid
    lathe(p, [(0.0, 0.0), (0.07, 0.0), (0.085, 0.1), (0.05, 0.2), (0.04, 0.26), (0.05, 0.28), (0.0, 0.27)], glaze[2], CLAY, 10, V(-0.02, 0, 0.2))
    beam(p, V(0.03, 0.22, 0.2), V(0.07, 0.12, 0.2), 0.018, kind=CLAY, col=glaze[2])          # the jug's handle
    return finish(p, "prop_crock_set", (V(0, 0.18, 0.05), (0.5, 0.36, 0.45)))


def build_herbs():
    """s3 rebuild (1 Dec: the bundles were smooth teardrops that read as gourds): each bundle is a bunch of stems tied at the top,
    hung head down from its peg by a loop of twine, the stems fanning out into leafy (or flowering) tips."""
    p = P(207)
    rng = p.rng
    box(p, V(0, 0.0, 0.02), (0.9, 0.08, 0.04), tone="dark")                                  # the rail on the wall (back at z 0)
    stem_c = (0.4, 0.42, 0.26)
    for i, x in enumerate((-0.32, -0.1, 0.12, 0.33)):
        beam(p, V(x, 0.0, 0.03), V(x, 0.0, 0.12), 0.025, tone="pale")                        # its pegs
        lathe(p, [(0.0, 0.0), (0.017, 0.0), (0.017, 0.01), (0.0, 0.012)], (0.6, 0.55, 0.45), WOOD, 8, V(x, -0.006, 0.12))   # the peg's head
        beam(p, V(x, 0.008, 0.105), V(x, -0.11, 0.105), 0.006, kind=CLOTH, col=(0.5, 0.42, 0.3))   # the twine, looped over the peg
        lc = [GREEN, (0.5, 0.5, 0.3), (0.44, 0.36, 0.42), (0.56, 0.52, 0.34)][i]
        flower = i == 2                                                                       # one bunch is lavender: purple heads
        L = rng.uniform(0.3, 0.38)
        tie = V(x, -0.11, 0.105)
        torus_y(p, tie + V(0, -0.012, 0), 0.016, 0.005, (0.5, 0.42, 0.3), CLOTH, 8, 4)        # the binding
        for k in range(9):                                                                    # the stems: tight at the tie, fanning below
            a = math.tau * k / 9 + rng.uniform(-0.3, 0.3)
            sp = rng.uniform(0.03, 0.065)
            top = tie + V(0.008 * math.cos(a), 0.02, 0.008 * math.sin(a))
            tip = tie + V(sp * math.cos(a), -L * rng.uniform(0.85, 1.0), sp * math.sin(a) * 0.7)
            beam(p, top, tip, 0.005, kind=CLOTH, col=stem_c)
            d = (tip - top).normalized()
            for m in range(4 if not flower else 2):                                           # leaves along the lower stem, angled out
                t = 0.45 + 0.17 * m
                at = top + (tip - top) * t
                side = Vector((math.cos(a + m * 1.9), 0, math.sin(a + m * 1.9)))
                R = Vector((0, 1, 0)).rotation_difference((d * 0.75 + side * 0.65).normalized()).to_matrix()
                box(p, at + R @ V(0, 0.022, 0), (0.03, 0.05, 0.005), R, kind=CLOTH, col=lc, taper=(0.3, 1.0))
            if flower:
                beam(p, tip - d * 0.06, tip + d * 0.005, 0.014, kind=CLOTH, col=(0.42, 0.34, 0.5))
    return finish(p, "prop_herb_bundle", (V(0, -0.2, 0.08), (0.9, 0.5, 0.16)))


def build_rug_round():
    p = P(208)
    cols = [WOOL, (0.42, 0.34, 0.28), (0.62, 0.5, 0.34), (0.36, 0.3, 0.36)]
    for k in range(6):                                                                       # braided rings, outermost first
        r0 = 0.8 - k * 0.13
        torus_y(p, V(0, 0.012, 0), r0 - 0.065, 0.065, cols[k % 4], CLOTH, 20 if k < 3 else 14, 4, None, 0.012)
    lathe(p, [(0.0, 0.0), (0.06, 0.0), (0.06, 0.018), (0.0, 0.018)], cols[1], CLOTH, 10)
    return finish(p, "prop_rug_round", (V(0, 0.01, 0), (1.6, 0.02, 1.6)))


def build_rug_long():
    p = P(209)
    W, L = 0.9, 2.4
    stripes = [(0.5, 0.3, 0.22), (0.66, 0.56, 0.38), (0.3, 0.34, 0.4), (0.66, 0.56, 0.38)]
    n = 12
    for i in range(n):
        z = -L / 2 + L * (i + 0.5) / n
        box(p, V(0, 0.008, z), (W, 0.016, L / n + 0.002), kind=CLOTH, col=stripes[i % 4] if 0 < i < n - 1 else stripes[0], jit=0.002)
    for sx in (-1, 1):
        box(p, V(sx * (W / 2 - 0.04), 0.017, 0), (0.06, 0.004, L - 0.1), kind=CLOTH, col=(0.7, 0.62, 0.42))
    for sz in (-1, 1):
        for j in range(14):
            x = -W / 2 + 0.05 + (W - 0.1) * j / 13
            box(p, V(x, 0.004, sz * (L / 2 + 0.05)), (0.012, 0.006, 0.1), kind=CLOTH, col=LINEN)   # the fringe
    return finish(p, "prop_rug_long", (V(0, 0.01, 0), (0.9, 0.02, 2.5)))


def build_candle():
    p = P(210)
    lathe(p, [(0.0, 0.0), (0.09, 0.0), (0.09, 0.015), (0.05, 0.03), (0.02, 0.05), (0.016, 0.2), (0.03, 0.22), (0.06, 0.235), (0.065, 0.25), (0.0, 0.245)],
          (0.38, 0.36, 0.34), IRON, 12)
    lathe(p, [(0.0, 0.0), (0.022, 0.0), (0.021, 0.11), (0.017, 0.13), (0.0, 0.14)], (0.9, 0.86, 0.74), WAX, 10, V(0, 0.245, 0))
    box(p, V(0.014, 0.3, 0.0), (0.008, 0.05, 0.012), kind=WAX, col=(0.9, 0.86, 0.74))         # a run of wax down its side
    # the finger ring (s3 fix, 1 Dec: it was a loose bar beside the stem): an upright loop on the +x side, its inner edge sunk in
    # the stem, a collar round the stem where it is forged on
    rings = []
    for i in range(17):
        a = math.tau * i / 16
        ctr = V(0.042 + 0.026 * math.cos(a), 0.13 + 0.026 * math.sin(a), 0)
        out = V(math.cos(a), math.sin(a), 0)
        rings.append([ctr + out * (0.006 * math.cos(math.tau * j / 6)) + V(0, 0, 0.006 * math.sin(math.tau * j / 6)) for j in range(6)])
    loft(p, rings, (0.38, 0.36, 0.34), IRON, True, False, False)
    lathe(p, [(0.0, 0.0), (0.024, 0.0), (0.026, 0.01), (0.024, 0.02), (0.0, 0.02)], (0.36, 0.34, 0.33), IRON, 12, V(0, 0.115, 0))
    return finish(p, "prop_candlestick", (V(0, 0.19, 0), (0.18, 0.39, 0.18)))


def build_toy():
    p = P(211)
    box(p, V(0, 0.03, 0), (0.12, 0.025, 0.3), tone="mid")                                    # the board
    for sx in (-0.07, 0.07):
        for sz in (-0.11, 0.11):
            wheel_x(p, V(sx, 0.03, sz), 0.03, 0.01, 4, (0.5, 0.4, 0.3), n=8)
    box(p, V(0, 0.16, 0), (0.07, 0.07, 0.2), tone="pale", jit=0.003)                          # the body
    for sx in (-0.025, 0.025):
        for sz in (-0.07, 0.07):
            box(p, V(sx, 0.09, sz), (0.022, 0.08, 0.022), tone="pale")
    beam(p, V(0, 0.18, 0.09), V(0, 0.26, 0.14), 0.05, tone="pale")                           # the neck
    box(p, V(0, 0.27, 0.17), (0.045, 0.045, 0.09), tone="pale")                              # the head
    box(p, V(0, 0.22, 0.11), (0.012, 0.06, 0.06), kind=CLOTH, col=(0.3, 0.24, 0.2))          # the mane
    beam(p, V(0, 0.15, -0.1), V(0, 0.09, -0.14), 0.015, kind=CLOTH, col=(0.3, 0.24, 0.2))    # the tail
    beam(p, V(0, 0.03, 0.15), V(0.06, 0.005, 0.38), 0.006, kind=CLOTH, col=(0.5, 0.42, 0.3)) # the string
    return finish(p, "prop_toy_horse", (V(0, 0.15, 0), (0.14, 0.3, 0.32)))


def build_letter():
    p = P(212)
    box(p, V(0.02, 0.002, 0.01), (0.21, 0.003, 0.29), kind=CLOTH, col=PAPER, R=rotm(0.25))
    box(p, V(0, 0.006, 0), (0.15, 0.005, 0.1), kind=CLOTH, col=(0.9, 0.86, 0.74), R=rotm(-0.1))
    box(p, V(0, 0.011, 0.005), (0.14, 0.004, 0.06), kind=CLOTH, col=PAPER, R=rotm(-0.1), taper=(0.6, 1.0))
    lathe(p, [(0.0, 0.0), (0.014, 0.0), (0.016, 0.003), (0.0, 0.005)], (0.55, 0.08, 0.06), WAX, 8, V(0.0, 0.012, 0.01))
    return finish(p, "prop_letter", (V(0, 0.01, 0), (0.24, 0.02, 0.3)))


def build_bookshelf():
    p = P(213)
    W, H, D = 1.2, 1.9, 0.34
    for sx in (-1, 1):
        box(p, V(sx * (W / 2 - 0.02), H / 2, 0), (0.04, H, D), tone="dark", jit=0.003)
    box(p, V(0, H - 0.02, 0), (W + 0.06, 0.04, D + 0.04), tone="dark")
    box(p, V(0, H / 2, -D / 2 + 0.01), (W - 0.04, H, 0.02), tone="grey")
    rng = p.rng
    book_cols = [(0.42, 0.18, 0.14), (0.22, 0.26, 0.34), (0.3, 0.34, 0.22), (0.5, 0.4, 0.28), (0.36, 0.3, 0.26)]
    for k in range(5):
        y = 0.05 + k * 0.44
        box(p, V(0, y, 0), (W - 0.06, 0.03, D - 0.02), tone="mid")
        box(p, V(0, y - 0.005, D / 2 - 0.01), (W - 0.06, 0.05, 0.025), tone="dark", taper=(1.0, 0.6))     # the shelf's front lip
        if k == 4:
            break
        x = -W / 2 + 0.06
        while x < W / 2 - 0.12:
            if rng.random() < 0.12:                                                           # a gap, or a box
                if rng.random() < 0.4:
                    box(p, V(x + 0.12, y + 0.1, 0), (0.22, 0.17, 0.22), tone="pale")
                    x += 0.27
                else:
                    x += 0.1
                continue
            t = rng.uniform(0.03, 0.07)
            h = rng.uniform(0.22, 0.34)
            lean = 0.0 if rng.random() < 0.85 else rng.uniform(0.15, 0.3)
            c = book_cols[rng.randrange(len(book_cols))]
            d = rng.uniform(0.18, 0.26)
            zf = 0.01 + d / 2 - rng.uniform(0.0, 0.03)                                         # spines not all flush (s3: a flat slab head on)
            # a rounded spine and a set-back page edge, so the row reads from straight in front
            sec = [(-t / 2, zf - d), (t / 2, zf - d), (t / 2, zf - 0.012), (t * 0.3, zf - 0.002), (0.0, zf), (-t * 0.3, zf - 0.002), (-t / 2, zf - 0.012)]
            ext(p, [(a_, -b_) for a_, b_ in sec], h, V(x + t / 2, y + 0.015 + h / 2 - lean * 0.05, 0), R=rotm(0, 0, -lean) @ Matrix.Rotation(-math.pi / 2, 3, 'X'),
                kind=CLOTH, col=c)
            for yb in (0.03, h - 0.03):                                                       # the raised bands on the spine
                box(p, V(x + t / 2 + math.sin(lean) * (yb - h / 2), y + 0.015 + yb - lean * 0.05, zf - 0.002), (t * 0.8, 0.008, 0.006), kind=CLOTH,
                    col=(0.55, 0.45, 0.25), R=rotm(0, 0, -lean))
            x += t + 0.004 + lean * 0.12
    return finish(p, "prop_bookshelf", (V(0, H / 2, 0), (W + 0.06, H, D + 0.04)))


def build_loom():
    p = P(214)
    W, H = 1.3, 1.85
    for sx in (-1, 1):
        beam(p, V(sx * W / 2, 0, -0.25), V(sx * W / 2, H, 0.05), 0.07, tone="dark")          # the uprights, leaning back
        beam(p, V(sx * W / 2, 0, -0.25), V(sx * W / 2, 0, 0.35), 0.06, tone="dark")          # the feet
    beam(p, V(-W / 2 - 0.08, H - 0.05, 0.04), V(W / 2 + 0.08, H - 0.05, 0.04), 0.09, tone="mid")      # the cloth beam
    beam(p, V(-W / 2, 1.05, -0.07), V(W / 2, 1.05, -0.07), 0.04, tone="pale")                 # the shed rod
    beam(p, V(-W / 2, 0.75, -0.11), V(W / 2, 0.75, -0.11), 0.04, tone="pale")                 # the heddle bar
    for i in range(18):                                                                      # the warp, weighted at the foot
        x = -W / 2 + 0.08 + (W - 0.16) * i / 17
        top, bot = V(x, H - 0.06, 0.04), V(x, 0.35, -0.18)
        beam(p, top, bot, 0.004, kind=CLOTH, col=LINEN)
        lathe(p, [(0.0, 0.0), (0.03, 0.0), (0.032, 0.05), (0.0, 0.06)], (0.5, 0.42, 0.32), CLAY, 5, bot + V(0, -0.06, 0))
    box(p, V(0, H - 0.3, 0.0), (W - 0.18, 0.45, 0.012), kind=CLOTH, col=(0.55, 0.32, 0.24), R=rotm(0, -0.16, 0), jit=0.003)   # woven cloth
    return finish(p, "prop_loom", (V(0, H / 2, 0.0), (W + 0.2, H, 0.6)))


def build_wheel():
    """A Saxony wheel (s3 rebuild, 1 Dec: a slat floated over the bench, the treadle lay loose on the floor, the frame was one plank):
    a sloping bench on four splayed legs, the wheel between two uprights with a crank, a footman down to a treadle hinged on a
    stretcher between the front legs, the flyer on its mother-of-all at the high end, a drive band, a dressed distaff."""
    p = P(215)
    T = 0.06                                                                                  # the bench's thickness

    def top(z):                                                                               # the bench's top face, low end at +z
        return 0.46 - 0.06 * z / 0.42

    beam(p, V(0, top(0.44) - T / 2, 0.44), V(0, top(-0.44) - T / 2, -0.44), 0.2, d2=T, tone="mid", jit=0.002)   # the bench
    for sz in (-0.36, 0.36):                                                                  # four splayed legs, tenoned in
        for sx in (-1, 1):
            beam(p, V(sx * 0.06, top(sz) - T + 0.03, sz), V(sx * 0.17, 0.0, sz * 1.3), 0.038, tone="dark")
    for sz in (-0.36, 0.36):                                                                  # stretchers, the front one the treadle's hinge
        f = 0.045 / (top(sz) - T)
        beam(p, V(-0.17 + 0.11 * f, 0.045, sz * (1.3 - 0.3 * f)), V(0.17 - 0.11 * f, 0.045, sz * (1.3 - 0.3 * f)), 0.026, tone="dark")
    ZW, YW, RW = 0.24, 0.86, 0.3                                                              # the wheel
    for sx in (-1, 1):
        beam(p, V(sx * 0.055, top(ZW) - T + 0.01, ZW), V(sx * 0.055, YW + 0.06, ZW), 0.036, tone="dark")      # its uprights
        lathe(p, [(0.0, 0.0), (0.022, 0.0), (0.026, 0.02), (0.012, 0.04), (0.0, 0.045)], (0.5, 0.42, 0.32), WOOD, 8, V(sx * 0.055, YW + 0.06, ZW))
    wheel_x(p, V(0, YW, ZW), RW, 0.02, 10, (0.6, 0.5, 0.38))
    wheel_x(p, V(0, YW, ZW), RW - 0.03, 0.012, 0, (0.55, 0.45, 0.34))                         # the rim's inner bead
    beam(p, V(-0.035, YW, ZW), V(0.035, YW, ZW), 0.06, tone="mid")                            # the hub
    beam(p, V(-0.09, YW, ZW), V(0.13, YW, ZW), 0.018, tone="dark")                               # the axle, out to the crank
    beam(p, V(0.12, YW + 0.008, ZW), V(0.12, YW - 0.07, ZW), 0.018, tone="dark")                 # the crank
    YT = 0.045 + 0.013                                                                        # the treadle, from its hinge to the footman
    a, b = V(0.03, YT, 0.44), V(0.03, 0.15, 0.06)
    beam(p, a + (a - b).normalized() * 0.03, b, 0.2, d2=0.022, tone="grey", jit=0.002)
    beam(p, V(0.12, 0.145 + 0.011, 0.075), V(0.12, YW - 0.06, ZW), 0.016, tone="dark")        # the footman, treadle to crank
    ZM = -0.3                                                                                 # the mother-of-all
    beam(p, V(0, top(ZM) - 0.02, ZM), V(0, 0.64, ZM), 0.06, tone="dark")                       # its post
    box(p, V(0, 0.665, ZM), (0.24, 0.05, 0.07), tone="mid")                                    # the bar
    lathe(p, [(0.0, 0.0), (0.03, 0.0), (0.03, 0.03), (0.018, 0.04), (0.0, 0.045)], (0.5, 0.42, 0.32), WOOD, 10, V(0, top(ZM) - 0.005, ZM - 0.06))   # tension knob
    YF = 0.75
    for sx in (-1, 1):
        box(p, V(sx * 0.1, 0.735, ZM), (0.03, 0.1, 0.04), tone="dark")                         # the maidens
    beam(p, V(-0.1, YF, ZM), V(0.1, YF, ZM), 0.012, tone="dark")                                # the flyer's shaft
    wheel_x(p, V(0.0, YF, ZM), 0.032, 0.01, 0, (0.5, 0.42, 0.32), n=12)                      # the whorl, in the wheel's plane
    beam(p, V(-0.012, YF, ZM), V(0.012, YF, ZM), 0.06, tone="mid")
    beam(p, V(0.03, YF, ZM), V(0.075, YF, ZM), 0.046, kind=CLOTH, col=(0.82, 0.8, 0.72))    # the bobbin, wound
    for sy in (-1, 1):                                                                        # the flyer's arms
        beam(p, V(0.022, YF, ZM), V(0.022, YF + sy * 0.05, ZM), 0.012, tone="pale")
        beam(p, V(0.022, YF + sy * 0.05, ZM), V(0.082, YF + sy * 0.05, ZM), 0.012, tone="pale")
    for top_, bot_ in (((0, YW + RW + 0.016, ZW), (0, YF + 0.04, ZM)), ((0, YW - RW - 0.016, ZW), (0, YF - 0.04, ZM))):    # the drive band
        beam(p, V(*top_), V(*bot_), 0.005, kind=CLOTH, col=(0.62, 0.56, 0.44))
    db = V(-0.06, top(-0.4) - 0.02, -0.4)                                                     # the distaff, and its wool
    dt = V(-0.06, 1.08, -0.44)
    beam(p, db, dt, 0.022, tone="pale")
    lathe(p, [(0.008, 0.0), (0.04, 0.04), (0.058, 0.12), (0.05, 0.2), (0.022, 0.26), (0.008, 0.28)], (0.82, 0.8, 0.72), CLOTH, 10,
          db + (dt - db) * 0.6)
    return finish(p, "prop_spinning_wheel", (V(0, 0.5, 0), (0.4, 1.0, 1.0)))


def build_bucket():
    p = P(216)
    n = 14
    for i in range(n):                                                                       # the staves
        a = math.tau * (i + 0.5) / n
        c0 = V(0.15 * math.cos(a), 0.0, 0.15 * math.sin(a))
        c1 = V(0.18 * math.cos(a), 0.34, 0.18 * math.sin(a))
        R = Vector((0, 1, 0)).rotation_difference((c1 - c0).normalized()).to_matrix() @ Matrix.Rotation(-a + math.pi / 2, 3, 'Y')
        box(p, (c0 + c1) / 2, (0.07, (c1 - c0).length, 0.016), R, tone="mid", jit=0.002)
    box(p, V(0, 0.02, 0), (0.27, 0.02, 0.27), tone="dark")
    for y, r in ((0.07, 0.158), (0.27, 0.176)):
        torus_y(p, V(0, y, 0), r, 0.008, (0.36, 0.34, 0.33), IRON, 16, 4)
    for sx in (-1, 1):
        box(p, V(sx * 0.19, 0.33, 0), (0.02, 0.06, 0.04), tone="dark")
    pts = [V(0.18 * math.cos(math.pi * i / 8), 0.36 + 0.18 * math.sin(math.pi * i / 8), 0) for i in range(9)]
    for a, b in zip(pts, pts[1:]):
        beam(p, a, b, 0.012, kind=CLOTH, col=(0.5, 0.42, 0.3))
    return finish(p, "prop_bucket", (V(0, 0.17, 0), (0.36, 0.34, 0.36)))


def build_cupboard():
    p = P(217)
    W, H, D = 1.0, 1.7, 0.48
    box(p, V(0, 0.95, 0), (W, 1.5, D), tone="mid", jit=0.003)          # a closed carcass (s3: open, its inside showed down the door edges)
    box(p, V(0, 0.95, -D / 2 + 0.01), (W - 0.04, 1.48, 0.02), tone="dark")
    for sx in (-1, 1):
        box(p, V(sx * 0.2525, 0.95, D / 2 + 0.008), (0.495, 1.46, 0.03), tone="mid", jit=0.002)   # the doors, edge to edge
        for (y, h) in ((1.3, 0.55), (0.62, 0.55)):
            box(p, V(sx * 0.2525, y, D / 2 + 0.026), (0.34, h, 0.012), tone="pale")              # the panels
        box(p, V(sx * 0.04, 0.95, D / 2 + 0.03), (0.02, 0.12, 0.03), kind=IRON)                # the pulls
        for y in (0.4, 1.5):
            box(p, V(sx * 0.46, y, D / 2 + 0.026), (0.08, 0.05, 0.01), kind=IRON)              # the hinges
    box(p, V(0, 0.1, 0), (W + 0.04, 0.2, D + 0.02), tone="dark")                               # the plinth
    box(p, V(0, 1.72, 0), (W + 0.08, 0.05, D + 0.06), tone="dark")                             # the cornice
    box(p, V(0, 1.72 + 0.02, -0.1), (W - 0.1, 0.01, 0.2), tone="dark")
    # crockery on the top, resting on the cornice (s3: they were flat lenses floating 0.11 m up): two bowls, a stack of plates, a jug
    TOP = 1.745
    bowl = [(0.0, 0.0), (0.045, 0.0), (0.05, 0.012), (0.085, 0.04), (0.1, 0.065), (0.094, 0.068), (0.078, 0.046), (0.04, 0.022), (0.0, 0.02)]
    for x, z, c in ((-0.36, -0.06, (0.7, 0.66, 0.56)), (-0.13, -0.1, (0.5, 0.44, 0.36))):
        lathe(p, bowl, c, CLAY, 14, V(x, TOP, z))
    for k in range(4):                                                                         # the plate stack
        lathe(p, [(0.0, 0.0), (0.06, 0.0), (0.06, 0.006), (0.11, 0.016), (0.11, 0.02), (0.0, 0.012)], (0.68, 0.62, 0.5) if k % 2 else (0.6, 0.54, 0.44),
              CLAY, 14, V(0.13, TOP + k * 0.012, -0.08))
    lathe(p, [(0.0, 0.0), (0.06, 0.0), (0.075, 0.08), (0.05, 0.17), (0.04, 0.22), (0.05, 0.24), (0.0, 0.235)], (0.48, 0.36, 0.26), CLAY, 12, V(0.38, TOP, -0.1))
    beam(p, V(0.43, 0.20 + TOP, -0.1), V(0.45, 0.09 + TOP, -0.1), 0.018, kind=CLAY, col=(0.48, 0.36, 0.26))   # the jug's handle
    return finish(p, "prop_cupboard", (V(0, 0.87, 0), (W + 0.08, 1.75, D + 0.06)))


def build_cauldron():
    p = P(218)
    _pot(p, V(0, 0.12, 0), 0.4, 0.5, legs=True, bail=False)                                   # (its legs reach 0.12 below the body)
    torus_y(p, V(0, 0.63, 0), 0.38, 0.03, (0.34, 0.32, 0.31), IRON, 18, 5)
    for sx in (-1, 1):
        torus_y(p, V(sx * 0.42, 0.54, 0), 0.06, 0.012, (0.34, 0.32, 0.31), IRON, 8, 4)
    beam(p, V(0.15, 0.52, 0.1), V(0.42, 0.87, 0.24), 0.02, tone="dark")                         # a ladle's handle in it
    return finish(p, "prop_cauldron", (V(0, 0.33, 0), (0.9, 0.66, 0.9)))


def build_sarcophagus():
    p = P(219)
    L, W, H = 2.2, 0.95, 0.72
    box(p, V(0, 0.05, 0), (W + 0.12, 0.1, L + 0.12), kind=STONE, col=STONE_C, jit=0.006)       # the plinth
    box(p, V(0, 0.1 + H / 2, 0), (W, H, L), kind=STONE, col=STONE_C, jit=0.006)
    for sx in (-1, 1):                                                                           # carved panels along the sides
        for k in range(3):
            box(p, V(sx * (W / 2 + 0.008), 0.1 + H * 0.5, -0.62 + k * 0.62), (0.016, H * 0.62, 0.5), kind=STONE, col=(0.5, 0.48, 0.46))
    for sz in (-1, 1):
        box(p, V(0, 0.1 + H * 0.5, sz * (L / 2 + 0.008)), (W * 0.6, H * 0.6, 0.016), kind=STONE, col=(0.5, 0.48, 0.46))
    # the lid: a slab and a low gable along its length, a carved cross on it
    box(p, V(0, 0.1 + H + 0.05, 0), (W + 0.08, 0.1, L + 0.08), kind=STONE, col=(0.64, 0.62, 0.58), jit=0.005)
    ext(p, [(-W / 2, 0.0), (W / 2, 0.0), (0.0, 0.14)], L, V(0, 0.1 + H + 0.1, 0.0), axis='z', kind=STONE, col=(0.62, 0.6, 0.56))   # (ext is centred on c along its depth)
    box(p, V(0, 0.1 + H + 0.25, 0.2), (0.05, 0.02, 1.0), kind=STONE, col=(0.5, 0.48, 0.46))
    box(p, V(0, 0.1 + H + 0.25, 0.45), (0.4, 0.02, 0.05), kind=STONE, col=(0.5, 0.48, 0.46))
    return finish(p, "prop_sarcophagus", (V(0, 0.5, 0), (W + 0.12, 1.0, L + 0.12)))


def build_urn():
    p = P(220)
    c = (0.56, 0.42, 0.3)
    lathe(p, [(0.0, 0.0), (0.1, 0.0), (0.12, 0.03), (0.2, 0.2), (0.23, 0.36), (0.2, 0.5), (0.11, 0.6), (0.1, 0.66), (0.13, 0.69), (0.0, 0.68)], c, CLAY, 14)
    for sx in (-1, 1):
        pts = [V(sx * (0.12 + 0.12 * math.sin(math.pi * i / 6)), 0.62 - 0.14 * i / 6, 0) for i in range(7)]
        for a, b in zip(pts, pts[1:]):
            beam(p, a, b, 0.022, kind=CLAY, col=c)
    lathe(p, [(0.0, 0.0), (0.13, 0.0), (0.12, 0.02), (0.04, 0.05), (0.03, 0.08), (0.0, 0.09)], c, CLAY, 12, V(0, 0.69, 0))
    torus_y(p, V(0, 0.4, 0), 0.225, 0.008, (0.3, 0.22, 0.16), CLAY, 16, 4)                     # a painted band
    return finish(p, "prop_urn", (V(0, 0.39, 0), (0.48, 0.78, 0.48)))


def build_censer():
    p = P(221)
    for k in range(3):
        a = math.tau * k / 3
        beam(p, V(0.3 * math.cos(a), 0.0, 0.3 * math.sin(a)), V(0.06 * math.cos(a), 0.85, 0.06 * math.sin(a)), 0.025, kind=IRON)
        box(p, V(0.3 * math.cos(a), 0.01, 0.3 * math.sin(a)), (0.06, 0.02, 0.06), kind=IRON)
    torus_y(p, V(0, 0.45, 0), 0.16, 0.012, (0.34, 0.32, 0.31), IRON, 12, 4)                    # the brace ring
    lathe(p, [(0.0, 0.0), (0.06, 0.0), (0.13, 0.06), (0.15, 0.12), (0.14, 0.14), (0.0, 0.12)], (0.4, 0.36, 0.3), IRON, 12, V(0, 0.84, 0))
    lathe(p, [(0.14, 0.0), (0.12, 0.06), (0.07, 0.14), (0.03, 0.2), (0.0, 0.22)], (0.42, 0.38, 0.32), IRON, 12, V(0, 0.98, 0))   # the lid
    for k in range(6):                                                                         # its piercings (dark slots)
        a = math.tau * k / 6
        box(p, V(0.105 * math.cos(a), 1.03, 0.105 * math.sin(a)), (0.03, 0.04, 0.012), kind=DARK, col=(0.05, 0.04, 0.04), R=rotm(-a))
    lathe(p, [(0.0, 0.0), (0.02, 0.0), (0.0, 0.04)], (0.4, 0.36, 0.3), IRON, 8, V(0, 1.2, 0))
    return finish(p, "prop_censer", (V(0, 0.6, 0), (0.62, 1.24, 0.62)))


def build_altar_cloth():
    p = P(222)
    W, L = 0.75, 2.0
    box(p, V(0, 0.004, 0), (W, 0.008, L), kind=CLOTH, col=(0.62, 0.6, 0.55), jit=0.001)
    for sx in (-1, 1):
        box(p, V(sx * (W / 2 - 0.06), 0.0095, 0), (0.05, 0.003, L - 0.12), kind=CLOTH, col=(0.55, 0.16, 0.12))
    for sz in (-1, 1):
        box(p, V(0, 0.0095, sz * (L / 2 - 0.06)), (W - 0.12, 0.003, 0.05), kind=CLOTH, col=(0.55, 0.16, 0.12))
        box(p, V(0, 0.0095, sz * (L / 2 - 0.25)), (0.06, 0.003, 0.2), kind=CLOTH, col=(0.62, 0.5, 0.2))    # a worked cross at each end
        box(p, V(0, 0.0095, sz * (L / 2 - 0.25)), (0.2, 0.003, 0.06), kind=CLOTH, col=(0.62, 0.5, 0.2))
        for j in range(5):
            x = -W / 2 + 0.1 + (W - 0.2) * j / 4
            box(p, V(x, 0.004, sz * (L / 2 + 0.04)), (0.03, 0.008, 0.08), kind=CLOTH, col=(0.62, 0.5, 0.2), taper=(0.4, 1.0))   # tassels
    return finish(p, "prop_altar_cloth", (V(0, 0.005, 0), (W, 0.01, L + 0.1)))


def build_cobweb():
    p = P(223)
    web = (0.8, 0.8, 0.78)
    # a quarter web in the plane just off the wall (z 0.03), its corner at the top left: radials and a sagging spiral
    corner = V(-0.3, 0.3, 0.03)
    rads = []
    for k in range(7):
        a = -math.pi / 2 * k / 6
        end = corner + V(0.62 * math.cos(a), 0.62 * math.sin(a), 0)
        beam(p, corner, end, 0.003, kind=CLOTH, col=web)
        rads.append(a)
    for s in range(6):
        r = 0.1 + s * 0.09
        pts = [corner + V(r * math.cos(a), r * math.sin(a), 0) + V(0, -0.012 * math.sin(math.pi * k / 6), 0) for k, a in enumerate(rads)]
        for a, b in zip(pts, pts[1:]):
            beam(p, a, b, 0.0025, kind=CLOTH, col=web)
    beam(p, corner + V(0.25, -0.2, 0), corner + V(0.3, -0.5, 0.05), 0.003, kind=CLOTH, col=web)       # a strand hanging loose
    return finish(p, "prop_cobweb", (V(0, 0, 0.03), (0.66, 0.66, 0.06)))


MODELS = [
    ("prop_bed_straw", build_bed, V(0, 0.4, 0)),
    ("prop_chest", build_chest, V(0, 0.3, 0)),
    ("prop_stool", build_stool, V(0, 0.25, 0)),
    ("prop_cradle", build_cradle, V(0, 0.3, 0)),
    ("prop_pot_hearth", build_pot, V(0, 0.2, 0)),
    ("prop_crock_set", build_crocks, V(0, 0.18, 0)),
    ("prop_herb_bundle", build_herbs, V(0, -0.2, 0.1)),
    ("prop_rug_round", build_rug_round, V(0, 0.0, 0)),
    ("prop_rug_long", build_rug_long, V(0, 0.0, 0)),
    ("prop_candlestick", build_candle, V(0, 0.2, 0)),
    ("prop_toy_horse", build_toy, V(0, 0.15, 0)),
    ("prop_letter", build_letter, V(0, 0.0, 0)),
    ("prop_bookshelf", build_bookshelf, V(0, 1.0, 0)),
    ("prop_loom", build_loom, V(0, 1.0, 0)),
    ("prop_spinning_wheel", build_wheel, V(0, 0.6, 0)),
    ("prop_bucket", build_bucket, V(0, 0.2, 0)),
    ("prop_cupboard", build_cupboard, V(0, 0.9, 0)),
    ("prop_cauldron", build_cauldron, V(0, 0.4, 0)),
    ("prop_sarcophagus", build_sarcophagus, V(0, 0.5, 0)),
    ("prop_urn", build_urn, V(0, 0.4, 0)),
    ("prop_censer", build_censer, V(0, 0.6, 0)),
    ("prop_altar_cloth", build_altar_cloth, V(0, 0.0, 0)),
    ("prop_cobweb", build_cobweb, V(0, 0.0, 0)),
]


# --- the hidden finds (core/world/realm/wonders/r39/hidden_finds.gd: the payoff of a clue trail; the assets audit, Part II: they were
# kit blocks while the clues that led to them were modelled). +Z is the trail's way; the game seats each on its lowest ground.
EARTH = (0.34, 0.27, 0.2)
BARK = (0.42, 0.34, 0.28)


def build_find_mound():
    p = P(301)
    rng = p.rng
    # a low heap of turned earth, 2.4 x 1.6, a pit dug in its middle where the chest sits (its floor at 0.22: the game's chest at 0.25)
    rings = []
    for k, (r, h) in enumerate(((1.0, 0.0), (0.92, 0.18), (0.7, 0.32), (0.5, 0.3), (0.42, 0.22))):
        rings.append([V(1.2 * r * math.cos(math.tau * i / 14) * (1.0 + rng.uniform(-0.05, 0.05) if k else 1.0), h,
                        0.8 * r * math.sin(math.tau * i / 14) * (1.0 + rng.uniform(-0.05, 0.05) if k else 1.0)) for i in range(14)])
    loft(p, rings, EARTH, CLOTH, True, False, True)
    for i in range(7):                                                                         # clods and stones thrown out of the pit
        a = rng.uniform(0, math.tau)
        box(p, V(1.3 * math.cos(a), 0.06, 0.9 * math.sin(a)), (rng.uniform(0.15, 0.3), 0.12, rng.uniform(0.12, 0.25)), rotm(a), kind=STONE,
            col=(0.42, 0.4, 0.37), jit=0.02)
    beam(p, V(1.4, 0.0, 0.0), V(1.0, 1.3, 0.3), 0.045, tone="dark")                             # the spade, driven in (nothing under y 0: GroundSeat seats the lowest point)
    box(p, V(1.43, 0.14, -0.01), (0.26, 0.26, 0.03), rotm(0.0, 0.0, 0.3), kind=IRON)
    box(p, V(0.98, 1.32, 0.3), (0.28, 0.05, 0.05), kind=WOOD, tone="dark")
    return finish(p, "hidden_find_mound", (V(0, 0.15, 0), (2.4, 0.3, 1.6)))


def build_find_stump():
    p = P(302)
    rng = p.rng
    # a hollow stump, 0.55 m across the top at 0.9 m (the chest sits in its mouth at 0.95), roots flaring into the ground
    lathe(p, [(0.0, 0.0), (0.72, 0.0), (0.66, 0.08), (0.57, 0.3), (0.53, 0.7), (0.55, 0.9), (0.4, 0.92), (0.38, 0.85)], BARK, WOOD, 12)
    lathe(p, [(0.0, 0.84), (0.39, 0.84), (0.0, 0.85)], (0.08, 0.06, 0.05), DARK, 12)              # the dark of the hollow
    for k in range(5):
        a = math.tau * k / 5 + rng.uniform(-0.2, 0.2)
        beam(p, V(0.45 * math.cos(a), 0.25, 0.45 * math.sin(a)), V(1.15 * math.cos(a), 0.08, 1.15 * math.sin(a)), 0.2, d2=0.16, tone="dark")
    for k in range(4):                                                                           # broken shards round the rim
        a = math.tau * k / 4 + 0.4
        box(p, V(0.5 * math.cos(a), 0.98, 0.5 * math.sin(a)), (0.12, rng.uniform(0.15, 0.35), 0.06), rotm(-a), kind=WOOD, col=BARK, taper=(0.4, 0.6))
    return finish(p, "hidden_find_stump", (V(0, 0.45, 0), (1.2, 0.9, 1.2)))


def build_find_ledge():
    p = P(303)
    rng = p.rng
    # a ledge of stacked slabs to 1.22 m (the kit keeps its solid; the chest at 1.32), each slab turned a little, moss on the tops
    for s in range(4):
        w, d = 2.4 - 0.3 * s, 1.8 - 0.2 * s
        y = 0.18 + 0.32 * s
        box(p, V(rng.uniform(-0.05, 0.05), y, rng.uniform(-0.05, 0.05)), (w, 0.3, d), rotm(0.2 * s), kind=STONE, col=STONE_C, jit=0.03)
        box(p, V(0.0, y + 0.155, 0.0), (w * 0.7, 0.015, d * 0.5), rotm(0.2 * s + 0.3), kind=CLOTH, col=(0.3, 0.38, 0.22), jit=0.02)
    for i in range(5):                                                                           # fallen pieces at its foot
        a = rng.uniform(0, math.tau)
        box(p, V(1.5 * math.cos(a), 0.1, 1.2 * math.sin(a)), (rng.uniform(0.3, 0.6), 0.2, rng.uniform(0.25, 0.45)), rotm(a), kind=STONE, col=STONE_C, jit=0.02)
    return finish(p, "hidden_find_ledge", (V(0, 0.6, 0), (2.2, 1.2, 1.6)))


MODELS += [
    ("hidden_find_mound", build_find_mound, V(0, 0.2, 0)),
    ("hidden_find_stump", build_find_stump, V(0, 0.5, 0)),
    ("hidden_find_ledge", build_find_ledge, V(0, 0.6, 0)),
]


def main_rooms():
    for name, fn, focus in MODELS:
        if ONLY and name not in ONLY:
            continue
        reset()
        MERGE.clear()
        global INDOOR
        INDOOR = not name.startswith("hidden_find")      # indoors: no moss at the foot (the finds stand outside)
        vis, col = fn()
        near = tri_count(vis)
        export(vis + [col], os.path.join(OUT, name + ".glb"))
        lo, hi = bounds(vis)
        print("PROP %-20s tris %5d  size x %.2f..%.2f  y %.2f..%.2f  z %.2f..%.2f" % (
            name, near, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z))


main_rooms()
