"""THE CHAIN SPAN (wave 2): the Order's 56 m chain-way over a gulf of the Far Reaches as a hero model, in place of
chain_span.gd's kit boxes. Two files:
  chain_span.glb       the gate pylons (twin piers of coursed stone 2.8 m square from deep in the ground to 9.5 m over the deck,
                       a string course, a corbelled cap with an iron cresset on each pier: the four fires are the code's),
                       the lintel with the Order's carved keystone and a hanging chain across each gate, banners on the
                       piers (w2c: they move in the weather's wind), the approach stairs (masonry flights from the deck down
                       into the ground at both ends, 30 steps of 0.34 m: the ground hides what it covers), the deck of oak
                       boards on cross-beams sagging 2.4 m to the middle, iron rails, the four cables of forged links in
                       iron prisms with diagonal hangers, lantern posts every 8 m (glass and flames lit), the midspan
                       platform with the keeper's brazier, a bench and a bedroll
  chain_span_toll.glb  the toll hut by the west gate: a plinth to the ground, plank walls, a lit window, a shingled roof
Frame: the span's own: x across (the code's -sd), y up, z along the span from the west deck end (the code's `a`, deck level);
the game places it at Transform3D(Basis(-sd, UP, d), a). Collision (chain_span-colonly): the deck, the platform, the piers,
lintels and caps, the stairs as ramps, the brazier and bench.

  tools/blender/run_guarded.sh blender -b -P tools/blender/props_w2/chain_span.py -- [--review DIR]
"""
import bpy
import bmesh
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector, Matrix
import w2_lib as L
import salt_ship as SS          # (Godot-frame helpers: B, gbox, gbeam, gtube, stairs_col, cresset, lamp)

REVIEW = L.arg("--review", "")
LEN, SAG = 56.0, 2.4
DEEP = 22.0                     # the piers and the stairs reach this far under the deck (the ground covers what it covers)
ST, ASH, TIM, IRON, CLOTH, ROPE = "w2s_hewn", "w2s_ashlar", "w2s_timber", "w2s_iron", "w2c_cloth", "w2c_timber"
rng = random.Random(7312)
B, gbox, gbeam, gtube = SS.B, SS.gbox, SS.gbeam, SS.gtube


def P_(t, lat, up):
    """The code's _pt(t, lat, up) in the span's frame."""
    u = 2.0 * t - 1.0
    return Vector((-lat, up - SAG * (1.0 - u * u), t * LEN))


def pylon(P, Pc, z, west):
    out = -1.0 if west else 1.0
    for s in (-1.0, 1.0):
        x = -s * 3.8
        top = 9.5
        # coursed shaft: 0.7 m courses, alternate courses a hair proud, each block's joints staggered
        y = -DEEP
        k = 0
        while y < top - 0.01:
            h = min(0.7, top - y)
            w = 2.8 + (0.04 if k % 2 else 0.0)
            gbox(P, ASH, (x, y + h * 0.5, z), (w, h - 0.02, w), bevel=0.03)
            y += h
            k += 1
        SS.gbox(Pc, "col", (x, (top - DEEP) * 0.5, z), (2.8, top + DEEP, 2.8))
        # the string course at 4 m and the corbelled cap
        gbox(P, ST, (x, 4.0, z), (3.2, 0.5, 3.2), bevel=0.05)
        SS.gbox(Pc, "col", (x, 4.0, z), (3.2, 0.5, 3.2))
        for i, (w, y0) in enumerate(((3.0, top), (3.3, top + 0.2), (3.5, top + 0.42))):
            gbox(P, ST, (x, y0 + 0.1, z), (w, 0.22, w), bevel=0.04)
        SS.gbox(Pc, "col", (x, top + 0.35, z), (3.5, 0.7, 3.5))
        cresset(P, Vector((x, top + 0.75, z)), 0.85)
        # a banner down the outer face of each pier (free at its foot)
        fx = x - s * 0.0
        a = Vector((fx + 0.8, 7.4, z + out * 1.45))
        L.grid_sheet(P, CLOTH, B(a), B(Vector((-1.6, 0, 0))), B(Vector((0, -5.0, 0))), 6, 14,
                     warp=lambda u, v: B(Vector((0, 0, 0.12 * math.sin(u * 6.0) * v))), free=lambda u, v: v ** 1.3,
                     keep=lambda u, v: v < 0.86 + 0.14 * math.sin(u * 17.0))
        gbeam(P, TIM, a + Vector((0.1, 0.05, 0)), a + Vector((-1.7, 0.05, 0)), 0.08, 0.08)
    # the lintel over the gate with its keystone, and a chain hanging across under it
    gbox(P, ST, (0, 7.4, z), (9.2, 1.6, 2.4), bevel=0.05)
    SS.gbox(Pc, "col", (0, 7.4, z), (9.2, 1.6, 2.4))
    gbox(P, ST, (0, 7.5, z + out * 1.22), (1.1, 1.9, 0.2), bevel=0.04)
    for q in range(16):
        t0, t1 = q / 16, (q + 1) / 16
        p0 = Vector((-3.4 + 6.8 * t0, 7.0 - 0.9 * 4 * t0 * (1 - t0), z + out * 1.0))
        p1 = Vector((-3.4 + 6.8 * t1, 7.0 - 0.9 * 4 * t1 * (1 - t1), z + out * 1.0))
        link(P, p0, p1, 0.2)
    # the approach: a masonry flight from the deck's end down into the ground, outward
    steps = 30
    head = Vector((0, 0, z - out * 0.1))
    run = 0.95 * steps
    lo = Vector((0, -0.34 * steps, z + out * (2.5 + run)))
    for i in range(steps):
        top_y = lo.y + 0.34 * (i + 1)
        zc = lo.z - out * (0.95 * (i + 0.5))
        # (2 Dec, the model eye review: 18 cm treads over open risers showed the gulf through the flight) each step a solid
        # block down into the ground, its sides in the flight's walls
        gbox(P, ST, (0, (top_y - DEEP) * 0.5, zc), (4.0, top_y + DEEP, 1.0), bevel=0.025)
    # the flight's body: a wedge of coursed stone under the treads, down to DEEP
    for sx in (-1, 1):
        for i in range(0, steps, 2):
            zc = lo.z - out * (0.95 * (i + 1.0))
            top_y = lo.y + 0.34 * (i + 1) - 0.18
            gbox(P, ASH, (sx * 1.85, (top_y - DEEP) * 0.5, zc), (0.32, top_y + DEEP, 1.9), bevel=0.02)
            gbox(P, ST, (sx * 1.9, top_y + 0.35, zc), (0.3, 0.7, 1.9), bevel=0.03)          # the parapet
    # the landing between the flight's head and the deck's first beam, on a block of coursed stone between the piers
    gbox(P, ST, (0, -0.1, z + out * 1.3), (4.2, 0.2, 2.6), bevel=0.03)
    gbox(P, ASH, (0, (-0.2 - DEEP) * 0.5, z + out * 1.35), (4.0, DEEP - 0.2, 2.5), bevel=0.02)
    SS.gbox(Pc, "col", (0, -0.1, z + out * 1.3), (4.2, 0.2, 2.6))
    SS.stairs_col(Pc, lo, Vector((0, 0.0, z + out * 2.5)), 4.0)


def link(P, a, b, size):
    """One stretch of forged chain: links turned alternately, a to b."""
    a, b = Vector(a), Vector(b)
    d = b - a
    n = max(1, int(d.length / (size * 0.8)))
    for i in range(n):
        c = a + d * ((i + 0.5) / n)
        ax = d.normalized()
        side = ax.cross(Vector((0, 1, 0)))
        if side.length < 1e-3:
            side = Vector((1, 0, 0))
        side.normalize()
        up = side.cross(ax).normalized()
        perp = up if i % 2 == 0 else side
        ring = [c + ax * (math.cos(t) * size * 0.5) + perp * (math.sin(t) * size * 0.28) for t in [math.tau * q / 10 for q in range(11)]]
        gtube(P, IRON, ring, [size * 0.09] * 11, sides=5, cap=True)      # (capped where the ring meets itself, 1 Dec: open ends)


def hoop(P, key, c, axis, R, r, sides=12, segs=24):
    """A closed ring (torus) of tube radius r round axis at c, radius R (Godot frame)."""
    c, axis = Vector(c), Vector(axis).normalized()
    ref = Vector((1, 0, 0)) if abs(axis.x) < 0.9 else Vector((0, 0, 1))
    u = axis.cross(ref).normalized()
    v = axis.cross(u).normalized()
    bm = P.of(key)
    rings = []
    for i in range(segs):
        a = math.tau * i / segs
        rad = u * math.cos(a) + v * math.sin(a)
        p = c + rad * R
        rings.append([bm.verts.new(B(p + (rad * math.cos(math.tau * k / sides) + axis * math.sin(math.tau * k / sides)) * r))
                      for k in range(sides)])
    for i in range(segs):
        r0, r1 = rings[i], rings[(i + 1) % segs]
        for k in range(sides):
            bm.faces.new((r0[k], r0[(k + 1) % sides], r1[(k + 1) % sides], r1[k]))


def cask(P, base, h, r):
    """salt_ship.cask with its iron hoops closed bands (theirs are open sleeves)."""
    a, b = base, base + Vector((0, h, 0))
    ax = b - a
    pts = [a + ax * t for t in (0.0, 0.12, 0.5, 0.88, 1.0)]
    gtube(P, TIM, pts, [r * 0.86, r * 0.95, r, r * 0.95, r * 0.86], sides=12)
    for t in (0.12, 0.88):
        L.cyl(P, IRON, B(a + ax * (t - 0.035)), B(a + ax * (t + 0.035)), r * 0.975, r * 0.975, seg=12)


def cresset(P, c, r):
    """salt_ship.cresset with its rim a closed ring."""
    for k in range(10):
        a = math.tau * k / 10
        p0 = c + Vector((math.cos(a) * r * 0.45, 0.0, math.sin(a) * r * 0.45))
        p1 = c + Vector((math.cos(a) * r, 0.7 * r, math.sin(a) * r))
        gbeam(P, IRON, p0, p1, 0.04, 0.04)
    hoop(P, IRON, c + Vector((0, 0.7 * r, 0)), (0, 1, 0), r, 0.03, sides=6, segs=20)
    gtube(P, IRON, [c + Vector((0, -0.08, 0)), c + Vector((0, 0.05, 0))], [r * 0.5, r * 0.45], sides=12)


def deck(P, Pc, Pw):
    n = 28
    for i in range(n):
        t0, t1 = i / n, (i + 1) / n
        p0, p1 = P_(t0, 0.0, -0.14), P_(t1, 0.0, -0.14)
        d = (p1 - p0)
        R = Matrix.Rotation(-math.atan2(d.y, d.z), 3, 'X')
        c = (p0 + p1) * 0.5
        SS.gbox(Pc, "col", c + Vector((0, -0.065, 0)), (4.0, 0.26, d.length + 0.1), R)     # (its top on the boards': 6.5 cm over them)
        # the cross-beam under, and the boards running along
        gbox(P, TIM, c + Vector((0, -0.2, 0)), (4.6, 0.22, 0.28), R, bevel=0.02)
        # the under-deck the boards are spiked to (1 Dec, the model eye review: through the boards' joints and the missing
        # ones the gulf showed straight through the deck)
        gbox(P, TIM, c + Vector((0, -0.06, 0)), (4.04, 0.05, d.length + 0.12), R)
        nb = 13
        for k in range(nb):
            if rng.random() < 0.03:
                continue
            x = -2.0 + (k + 0.5) * 4.0 / nb
            gbox(P, TIM, c + Vector((x, 0.02, 0)), (4.0 / nb - 0.02, 0.09, d.length + 0.06), R, bevel=0.006)
    # rails on iron posts
    for s in (-1, 1):
        for i in range(n):
            gbeam(P, IRON, P_(i / n, s * 2.05, 1.0), P_((i + 1) / n, s * 2.05, 1.0), 0.07, 0.07)
            gbeam(P, IRON, P_(i / n, s * 2.05, 0.0), P_(i / n, s * 2.05, 1.05), 0.06, 0.06)
    # lantern posts every 8 m on the rails (the code's lamps light every other one)
    for i in range(6):
        t = (i + 0.5) / 6
        for s in (-1, 1):
            p = P_(t, s * 2.1, 1.0)
            gbeam(P, IRON, p - Vector((0, 1.05, 0)), p + Vector((0, 0.25, 0)), 0.06, 0.06)
            gbeam(P, IRON, p + Vector((0, 0.2, 0)), p + Vector((s * -0.0, 0.2, 0)) + Vector((-s * 0.35, 0, 0)), 0.04, 0.04)
            SS.lamp(P, p + Vector((-s * 0.35, -0.42, 0)), 0.36)


CABLE_TOP = 8.4


def cable_y(t):
    """The cables' height over t (0..1 along the span)."""
    u = 2.0 * t - 1.0
    mid_y = P_(0.5, 0.0, 0.0).y + 2.6
    return CABLE_TOP - (CABLE_TOP - mid_y) * (1.0 - u * u)


def cables(P):
    n = 24
    top = CABLE_TOP
    mid_y = P_(0.5, 0.0, 0.0).y + 2.6
    for s in (-1, 1):
        x = -s * 3.8
        prev = Vector((x, top, 0.0))
        for i in range(1, n + 1):
            t = i / n
            u = 2.0 * t - 1.0
            y = top - (top - mid_y) * (1.0 - u * u)
            cur = Vector((x, y, t * LEN))
            link(P, prev, cur, 0.42)
            if i % 3 == 0 and i < n:
                gbeam(P, IRON, cur, P_(t, s * 2.05, 0.0), 0.06, 0.06)
                gtube(P, IRON, [cur + Vector((0, 0.15, 0)), cur - Vector((0, 0.15, 0))], [0.12, 0.12], sides=8)   # the clamp
            prev = cur


def midspan(P, Pc):
    p0, p1 = P_(0.43, 0.0, -0.14), P_(0.57, 0.0, -0.14)
    for s in (-1, 1):
        a = p0 + Vector((-s * 3.4, 0, -0.05))
        b = p1 + Vector((-s * 3.4, 0, 0.05))
        d = b - a
        R = Matrix.Rotation(-math.atan2(d.y, d.z), 3, 'X')
        SS.gbox(Pc, "col", (a + b) * 0.5 + Vector((0, -0.065, 0)), (2.8, 0.26, d.length), R)
        for k in range(9):
            x = -1.4 + (k + 0.5) * 2.8 / 9
            gbox(P, TIM, (a + b) * 0.5 + Vector((x, 0.02, 0)), (2.8 / 9 - 0.02, 0.09, d.length), R, bevel=0.006)
        # (2 Dec: the platform's boards were gapped over the gulf with nothing under them) boards under, joists out from the
        # deck's cross-beams, each hung from the cable over it by an iron rod
        gbox(P, TIM, (a + b) * 0.5 + Vector((0, -0.06, 0)), (2.84, 0.05, d.length + 0.02), R)
        for t in (0.08, 0.5, 0.92):
            c = a.lerp(b, t)
            j0, j1 = c + Vector((s * 1.6, -0.2, 0)), c + Vector((-s * 1.45, -0.2, 0))
            gbeam(P, TIM, j0, j1, 0.16, 0.22)
            if t == 0.5:
                continue                                 # (the brazier stands on the cable's line there)
            hx = -s * 3.8
            foot = Vector((hx, c.y - 0.31, c.z))
            gbeam(P, IRON, foot, Vector((hx, cable_y(c.z / LEN), c.z)), 0.05, 0.05)
            gbox(P, IRON, foot + Vector((0, 0.11, 0)), (0.08, 0.26, 0.2))                  # the stirrup round the joist
        for t in (0.0, 0.5, 1.0):
            c = a.lerp(b, t)
            gbeam(P, IRON, c + Vector((-s * 1.4, 0, 0)), c + Vector((-s * 1.4, 1.05, 0)), 0.06, 0.06)
        gbeam(P, IRON, a + Vector((-s * 1.4, 1.0, 0)), b + Vector((-s * 1.4, 1.0, 0)), 0.07, 0.07)
    # the keeper's brazier (the fire is the code's), the bench, a bedroll by it
    bp = P_(0.5, -3.4, 0.0)
    SS.gbox(Pc, "col", bp + Vector((0, 0.45, 0)), (1.0, 0.9, 1.0))
    for k in range(3):
        a = math.tau * k / 3
        gbeam(P, IRON, bp + Vector((math.cos(a) * 0.45, 0, math.sin(a) * 0.45)), bp + Vector((math.cos(a) * 0.3, 0.75, math.sin(a) * 0.3)), 0.06, 0.06)
    cresset(P, bp + Vector((0, 0.75, 0)), 0.55)
    # (the bench stands by the rail, the keeper's chest in front of it at 3.6: they stood in each other)
    c0, c1 = P_(0.47, 4.35, 0.5), P_(0.53, 4.35, 0.5)
    SS.gbox(Pc, "col", (c0 + c1) * 0.5, (0.5, 0.12, (c1 - c0).length))
    gbox(P, TIM, (c0 + c1) * 0.5, (0.5, 0.1, (c1 - c0).length), bevel=0.015)
    for p in (P_(0.47, 4.35, 0.2), P_(0.53, 4.35, 0.2)):
        gbox(P, TIM, p, (0.3, 0.4, 0.3), bevel=0.02)
    bed = P_(0.5, 3.6, 0.05) + Vector((0, 0, 1.6))
    gtube(P, "w2s_cloth", [bed + Vector((0.0, 0.0, -0.9)), bed + Vector((0.0, 0.03, 0.0)), bed + Vector((0.0, 0.0, 0.9))], [0.22, 0.25, 0.22], sides=8)


def toll(P, Pc, Pw):
    """The toll hut in its own frame (origin on the ground at its centre, the same axes as the span)."""
    gbox(P, ST, (0, -0.8, 0), (4.4, 2.2, 3.8), bevel=0.04)
    SS.gbox(Pc, "col", (0, -0.8, 0), (4.4, 2.2, 3.8))
    gbox(P, TIM, (0, 0.32, 0), (4.2, 0.08, 3.6))
    sl = 0.4 / 4.8                                       # the roof's fall (the rafters 3.0 at the front to 3.4 at the back)
    for s in (-1, 1):
        SS.gbox(Pc, "col", (-s * 2.0, 1.6, 0), (0.25, 2.8, 3.6))
        for k in range(12):
            gbox(P, TIM, (-s * 2.0, 1.6, -1.65 + k * 0.3), (0.12, 2.8, 0.28), bevel=0.01)
        gbox(P, TIM, (-s * 2.0, 1.6, 0), (0.3, 2.9, 0.22), bevel=0.02)
        # (2 Dec: the boards' joints and the wedge under the roof's fall showed through) boarding inside, and the gable's
        # wedge up to the rafters closed with boards
        gbox(P, TIM, (-s * 1.92, 1.6, 0.0), (0.03, 2.8, 3.6))
        for k in range(12):
            zz = -1.65 + k * 0.3
            top = 3.0 + (zz + 2.4) * sl
            gbox(P, TIM, (-s * 2.0, (2.98 + top + 0.07) * 0.5, zz), (0.11, top + 0.07 - 2.98, 0.28), bevel=0.006)
    SS.gbox(Pc, "col", (0, 1.6, 1.7), (4.2, 2.8, 0.25))
    for k in range(14):
        gbox(P, TIM, (-1.95 + k * 0.3, 1.6, 1.7), (0.28, 2.8, 0.12), bevel=0.01)
    gbox(P, TIM, (0, 1.6, 1.62), (4.0, 2.8, 0.03))
    ft = 3.0 + (1.72 + 2.4) * sl + 0.065
    gbox(P, TIM, (0, (2.95 + ft) * 0.5, 1.72), (4.2, ft - 2.95, 0.1), bevel=0.01)       # the frieze under the eave
    # the front (toward -z: the gate road) open over a counter, a lit window in the west wall
    gbox(P, TIM, (0, 1.0, -1.75), (4.2, 0.12, 0.5), bevel=0.02)
    gbox(Pw, "w2e_window", (0, 1.8, -1.8), (1.4, 0.9, 0.04))
    for dx in (-0.75, 0.0, 0.75):
        gbox(P, TIM, (dx, 1.8, -1.85), (0.08, 1.0, 0.1))
    for s in (-1, 1):
        gbox(P, TIM, (-s * 2.0, 1.6, -1.75), (0.25, 2.8, 0.25), bevel=0.02)
    gbox(P, TIM, (0, 3.0, -1.75), (4.3, 0.22, 0.22), bevel=0.02)
    # the roof: a lean of shingles over rafters, overhanging
    SS.gbox(Pc, "col", (0, 3.1, 0), (4.8, 0.3, 4.2))
    # (1 Dec, the model eye review: the shingles were laid at 0.18 over rafters at 0.083, under the wall head at the front
    # and lifted 0.4 m off the rafters at the back; now they lie on them)
    R = Matrix.Rotation(-math.atan(sl), 3, 'X')
    for r in range(14):
        z = -2.3 + r * 0.33
        x = -2.5
        while x < 2.5:
            w = rng.uniform(0.16, 0.28)
            zc = z + 0.2
            gbox(P, TIM, (x + w / 2, 3.0 + (zc + 2.4) * sl + 0.07 + 0.016 + 0.012 * (r % 2), zc), (w - 0.012, 0.03, 0.62), R)
            x += w
    for k in range(6):
        gbeam(P, TIM, (-2.4 + k * 0.96, 3.0, -2.4), (-2.4 + k * 0.96, 3.4, 2.4), 0.1, 0.14)
    # barrels outside, a rope from the hut to the gate's rail
    for (x, z) in ((3.4, 0.0), (3.4, 1.0)):
        cask(P, Vector((-x, 0.45, z)), 0.9, 0.34)      # on the hillside, which stands half a metre over the floor here


def main():
    L.reset()
    P, Pc, Pw = L.Parts(), L.Parts(), L.Parts()
    pylon(P, Pc, 0.0, True)
    pylon(P, Pc, LEN, False)
    deck(P, Pc, Pw)
    cables(P)
    midspan(P, Pc)
    L.roughen(P, ASH, 0.01, 1.2, seed=7.0)
    objs = L.finish(P, "Span", smooth_keys=(IRON, "w2s_cloth"))
    L.vertex_ao(objs, samples=16, dist=2.0)
    bmesh.ops.recalc_face_normals(Pc.of("col"), faces=Pc.of("col").faces[:])     # (2 Dec: the stairs' ramps and head slabs were inside out)
    col = L.colonly(Pc, "chain_span")
    lods = L.lods(objs, ratios=(0.35, 0.1), min_tris=2000)
    L.export(objs + lods + [col], os.path.join(L.MODELS, "chain_span.glb"), "chain_span", fix=False)
    L.save_blend("chain_span")
    # the toll hut, apart
    for o in list(bpy.data.objects):
        o.hide_render = True
        o.hide_set(True)
    T, Tc, Tw = L.Parts(), L.Parts(), L.Parts()
    toll(T, Tc, Tw)
    tobjs = L.finish(T, "Toll")
    tw = L.finish(Tw, "TollWin", toned=False)
    L.vertex_ao(tobjs, samples=16, dist=1.0)
    tcol = L.colonly(Tc, "chain_span_toll")
    L.export(tobjs + tw + [tcol], os.path.join(L.MODELS, "chain_span_toll.glb"), "chain_span_toll", fix=False)
    if REVIEW:
        for o in list(bpy.data.objects):
            o.hide_render = False
            o.hide_set(False)
        for o in tobjs + tw:
            o.location = B(Vector((-6.5, 0.0, -7.5)))
        L.review("chain_span", REVIEW, [(B((30.0, 6.0, 28.0)), B((0, 2.0, 28.0)), 24), (B((8.0, 3.0, -24.0)), B((0, 3.0, 4.0)), 28),
                                       (B((1.2, 1.8, 20.0)), B((0, 1.0, 34.0)), 30), (B((-10.0, 2.5, -14.0)), B((-6.5, 1.5, -7.5)), 32)],
                 size=(1280, 720), samples=40, warm=[(B((x, 10.6, z)), 300.0) for x in (-3.8, 3.8) for z in (0.0, LEN)] + [(B((3.4, 0.2, 28.0)), 120.0)],
                 moon=0.5, ground=-3.0)


if __name__ == "__main__":
    main()
