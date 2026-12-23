"""The ruined watchtower by the green (core/world/realm/realm_wayfinding.gd climb_tower), modelled as dressed masonry: it was one
5 m kit box with flat strips round it, beside Hearthward's modelled houses. The LOOK only: the game keeps the kit's boxes as the
collision (OssKit.visual off), laid by the same numbers, so the climb up the four buttress blocks is exactly what it was.

  tools/blender/run.sh green_watchtower.py -- [--preview DIR]

  green_watchtower.glb   a solid stump 5 m square and 8.1 m high: coursed facing with quoins, a battered plinth, two string courses, two
                         recessed slits in the -z and -x faces, putlog holes; four broken buttress piers stepping up the +z face, 1.7 m
                         each; a flagged top behind a broken parapet, open over the last pier; the fallen crown at the -x foot

Frame: Blender x = the game's local x, Blender y = the game's -z, Blender z = up; the origin is the tower's middle on the ground.
The numbers below are climb_tower's: change them there and here together.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from reach_west_lib import *     # noqa: F401,F403
import reach_west_lib as L

HALF = 2.5
TOP = 8.1
FOOT = -0.6
RISE = 1.7
PARAPET = 0.85
COURSE = 0.425                    # four to a buttress step
MERLONS = [(0, 0.55), (1, 0.4), (3, 0.6)]                                       # (climb_tower's MERLONS: which of four, how high)
FALLEN = [(-3.4, -1.9, 0.95, 0.5, 0.8, 0.4), (-3.9, -0.5, 0.7, 0.4, 0.9, 1.3), (-3.2, 0.5, 1.05, 0.55, 0.75, 2.2),
          (-4.2, 1.2, 0.6, 0.35, 0.6, 0.2), (-3.3, 2.1, 0.8, 0.45, 0.65, 2.8)]      # (its FALLEN: x, z, size x y z, yaw)


def stone(c, size, yaw=0.0, bevel=0.045, warp=0.012, roll=0.0, pitch=0.0):
    """A dressed block at the game's (x, y, z), size (x, y, z)."""
    L.dbox(None, "ashlar", (c[0], -c[2], c[1]), (size[0], size[2], size[1]), yaw=yaw, bevel=bevel, warp=warp, roll=roll, pitch=pitch)


def shaft(rnd):
    face = HALF - 0.09                                           # the core's face: the facing stones stand out of it to the collider's
    th = 0.5
    c = face - th * 0.5
    slit_u = c + 0.0

    def solid_with(slits):
        def solid(u, v):
            return not (slits and any(L.rect_hole(u, v, slit_u, 0.32, y - 0.55 - FOOT, y + 0.55 - FOOT) for y in (4.2, 6.6)))
        return solid
    # (plan a, plan b, slits): each run so that its normal looks out
    for a, b, slits in (((c, c), (-c, c), True), ((-c, c), (-c, -c), True), ((-c, -c), (c, -c), False), ((c, -c), (c, c), False)):
        d = (b[0] - a[0], b[1] - a[1])
        out = (-d[1], d[0])
        side = 1 if out[0] * (a[0] + b[0]) + out[1] * (a[1] + b[1]) > 0 else -1
        L.wall_run(None, None, "ashlar", a, b, FOOT, TOP - FOOT, th, solid_with(slits), rnd, ch=0.36, col=False, blk=(0.6, 1.15),
                   faces=(side,), ends=(-0.12, -0.12))
    # quoins, long and short by turns
    n = int((TOP - 0.1) / COURSE)
    for sx in (-1, 1):
        for sz in (-1, 1):
            for j in range(n):
                y = 0.05 + COURSE * (j + 0.5)
                lx, lz = (0.8, 0.46) if (j + (sx > 0)) % 2 else (0.46, 0.8)
                k = 0.012 + rnd.uniform(0.0, 0.02)
                stone((sx * (HALF + k - lx * 0.5), y, sz * (HALF + k - lz * 0.5)), (lx, COURSE * 0.95, lz), bevel=0.05, warp=0.015)
    # string courses
    for y in (3.2, 6.4):
        for s in range(4):
            u = -HALF - 0.08
            while u < HALF + 0.08 - 0.01:
                ln = min(rnd.uniform(0.7, 1.25), HALF + 0.08 - u)
                if HALF + 0.08 - (u + ln) < 0.4:
                    ln = HALF + 0.08 - u
                m = u + ln * 0.5
                p = {0: (m, y, HALF - 0.05), 1: (m, y, -HALF + 0.05), 2: (HALF - 0.05, y, m), 3: (-HALF + 0.05, y, m)}[s]
                if not (rnd.random() < 0.1 and y > 4.0):              # (one gone here and there on the upper)
                    stone(p, (ln - 0.015, 0.2, 0.32) if s < 2 else (0.32, 0.2, ln - 0.015), bevel=0.05, warp=0.01)
                u += ln
    # the plinth, a battered course round the foot
    ph = HALF + 0.3
    for s in range(4):
        for row, (y0, y1, outd) in enumerate(((FOOT, 0.42, 0.0), (0.42, 0.9, 0.07))):
            u = -ph + outd
            while u < ph - outd - 0.01:
                ln = min(rnd.uniform(0.8, 1.4), ph - outd - u)
                if ph - outd - (u + ln) < 0.45:
                    ln = ph - outd - u
                m, e = u + ln * 0.5, ph - outd - 0.2
                p = {0: (m, (y0 + y1) * 0.5, e), 1: (m, (y0 + y1) * 0.5, -e), 2: (e, (y0 + y1) * 0.5, m), 3: (-e, (y0 + y1) * 0.5, m)}[s]
                stone(p, (ln - 0.015, y1 - y0, 0.4) if s < 2 else (0.4, y1 - y0, ln - 0.015), bevel=0.07 if row else 0.04, warp=0.018)
                u += ln


def piers(rnd):
    """Four buttress piers up the +z face, each RISE over the last, coursed in blocks the pier's whole depth."""
    for i in range(4):
        x0 = -HALF + 0.1 + 1.2 * i
        top = RISE * (i + 1)
        n = round((top - 0.0) / COURSE)
        for j in range(-1, n):
            y = COURSE * (j + 0.5)
            low = j * COURSE < RISE * i - 0.01 and i > 0              # (behind the pier before it: only its front shows)
            z0, z1 = HALF - 0.06, HALF + 1.0
            last = j == n - 1
            cuts = [0.0, 1.2] if (j + i) % 2 and not last else [0.0, rnd.uniform(0.45, 0.75), 1.2]
            for a, b in zip(cuts, cuts[1:]):
                w = b - a
                h = COURSE
                chip = last and rnd.random() < 0.5
                stone((x0 + (a + b) * 0.5, y - (0.03 if chip else 0.0), (z0 + z1) * 0.5), (w - 0.012, h - (0.05 if chip else 0.008), z1 - z0 + rnd.uniform(-0.02, 0.02)),
                      bevel=0.09 if last else 0.045, warp=0.03 if last else (0.0 if low else 0.014))


def crown(rnd):
    # the flags of the top
    n = 4
    s = (HALF * 2.0 - 0.7) / n
    for i in range(n):
        for k in range(n):
            stone((-HALF + 0.35 + s * (i + 0.5), TOP - 0.06, -HALF + 0.35 + s * (k + 0.5)), (s - 0.02, 0.14, s - 0.02), yaw=rnd.uniform(-0.01, 0.01),
                  bevel=0.03, warp=0.008)
    # the parapet: two courses of blocks, the upper broken; open over the last pier (+z face, x 0.9 .. 2.5)
    runs = [((-HALF, -HALF), (HALF, -HALF)), ((-HALF, HALF), (0.9, HALF)), ((-HALF, -HALF + 0.35), (-HALF, HALF - 0.35)), ((HALF, -HALF + 0.35), (HALF, HALF - 0.35))]
    for r, (a, b) in enumerate(runs):
        along_x = a[1] == b[1]
        ln = abs(b[0] - a[0]) if along_x else abs(b[1] - a[1])
        inn = -0.175 if (a[1] if along_x else a[0]) > 0 else 0.175
        for row in range(2):
            u = 0.0
            while u < ln - 0.01:
                w = min(rnd.uniform(0.55, 0.95), ln - u)
                if ln - (u + w) < 0.3:
                    w = ln - u
                h = PARAPET * 0.5
                y = TOP + h * (row + 0.5)
                worn = rnd.uniform(0.0, 0.16) if row else 0.0
                m = u + w * 0.5
                p = (a[0] + m, y - worn * 0.5, a[1] + inn) if along_x else (a[0] + inn, y - worn * 0.5, a[1] + m)
                stone(p, (w - 0.012, h - worn, 0.35) if along_x else (0.35, h - worn, w - 0.012), bevel=0.05 + 0.03 * row, warp=0.012 + 0.02 * row)
                u += w
    for i, mh in MERLONS:
        u = -HALF + 0.6 + 1.25 * i
        h = mh + 0.22                                        # (down into the worn course under it)
        stone((u, TOP + PARAPET + mh - h * 0.5, -HALF + 0.175), (0.6, h, 0.38), bevel=0.08, warp=0.035)
        stone((-HALF + 0.175, TOP + PARAPET + mh - h * 0.5, u), (0.38, h, 0.6), bevel=0.08, warp=0.035)


def fallen(rnd):
    for x, z, sx, sy, sz, yaw in FALLEN:
        stone((x, 0.18, z), (sx, sy, sz), yaw=yaw, bevel=0.07, warp=0.035, roll=rnd.uniform(-0.1, 0.1), pitch=rnd.uniform(-0.12, 0.12))
    for i in range(16):
        s = rnd.uniform(0.14, 0.34)
        x, z = rnd.uniform(-HALF - 2.1, -HALF - 0.45), rnd.uniform(-HALF - 0.2, HALF + 0.4)
        L.MASON.lump((x, -z, s * 0.25), (s, s * rnd.uniform(0.7, 1.0), s * 0.6), rnd=rnd, tone=0.8)


reset()
rnd = L.rnd_for(7711)
L.mason_begin(7711)
P = Parts()
shaft(rnd)
piers(rnd)
crown(rnd)
fallen(rnd)
# the dark at the back of the slits
for y in (4.2, 6.6):
    box(P, "iron", (0.0, HALF - 0.52, y), (0.5, 0.04, 1.3))
    box(P, "iron", (-HALF + 0.52, 0.0, y), (0.04, 0.5, 1.3))
objs = finish(P, "Watch") + L.mason_end("Watch")
# one quarry: the quoins' and piers' blocks came out bluer and pinker than the facing between them (the moss keeps its green)
for o in objs:
    ca = o.data.color_attributes.get("Col")
    for d in (ca.data if ca else []):
        r, g, b, a = d.color
        if g < max(r, b) * 1.04:
            m = (r + g + b) / 3.0
            d.color = (m * 1.02 + (r - m) * 0.3, m + (g - m) * 0.3, m * 0.96 + (b - m) * 0.3, a)
import flicker_lib      # noqa: E402  (doubled coplanar faces removed, partly covered ones 10 mm proud)
flicker_lib.fix_objects(objs, label="green_watchtower.glb")
export(objs, os.path.join(MODELS, "props", "green_watchtower.glb"), "green_watchtower")
preview(objs, "green_watchtower", [((7.5, -13, 3.2), (0, 0, 4.2), 30), ((-11, 9, 5.0), (0, 0, 3.8), 32), ((5, -9, 13), (0, 0, 7), 32)], size=(800, 760))
print("WATCHTOWER %d tris" % sum(tris(o) for o in objs))
