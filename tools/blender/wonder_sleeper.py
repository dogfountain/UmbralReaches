"""THE SLEEPER (core/world/realm/wonders/r39/the_sleeper.gd), SCULPTED (Luke, 22 Nov: "The sleeper looks so ugly and if the orange
is suppose to be lava it's terrible"). The box-and-loft model (rounded blocks, a masonry-box chest, flat orange bands for embers)
is gone: the colossus is ONE body, a signed-distance sculpt of the Order's stone (quad_sdf: smooth unions of round cones,
ellipsoids and rounded boxes, carved), meshed once with surface nets, so the legs, hips, chest, arms, gorget and helm flow into
each other as a single weathered figure lying half sunk in the heather.

Its fire is the realm's ONE lava (world/zones/lava_look.gdshaderinc): the furnace-heart leaks through the stone. Seams of molten
rock run at the joints (ankles, knees, the waist and the belt, the neck, the shoulders, elbows and wrists) and a crazed net of
fissures spreads over the chest from the heart, thinning out over the limbs; the eye sockets, the breaths of the visor, the
flue's mouth and the bowl in the hand are pools of it. The seams are not a second mesh or a flat colour: every vertex carries
its seam value and its heat in UV (x: 1 at a seam's middle, 0.5 at its edge, 0 off it; y: heat 0..1) and the game's
sleeper_body.gdshader draws the stone (the hewn set, triplanar) and the lava from them, so a seam's edge is a clean contour, not
the mesh's stair-stepped faces. The seams are grooved into the stone (0.45 m) with a raised crust lip.

  tools/blender/run.sh wonder_sleeper.py -- [--preview DIR]

  wonder_sleeper.glb   Sleeper__body         the sculpt (vertex colour: the stone's weathering, moss, soot; UV: seam, heat)
                       Sleeper-colonly       its collision (the decimated body): the exterior's walls, decks and the hall's
                                             walls and roof. The game keeps its own kit for the hall's floor, the flights, the
                                             landing, the dais, the ribs, the basin's iron and the stair to the wound.

Gameplay forms kept from the kit's layout (game frame: x across toward the outstretched right arm, y up from the datum y0,
z along the body, feet -46, crown 52): the chest's deck flat at 11 over x +-7.8 with the stair's well (x -7..-1.9, z 2.8..12)
and three oculi, the hollow heart-hall (x +-9, y -0.2..10, z 1..26), the wound in the east flank (z 6..11, up to 4.6), the lit
slits; the right shoulder deck at 11 (x 10.3..18.7), the elbow's six steps down to the forearm bridge at 9 (z 18.4..26.1,
flanges), the palm at 9 (x 34..46.4, z 14..30) with the fingers curled up round the bowl at (41, 22); the gorget at 11, the chin's
nine steps up to the face at 14.2 (x +-4.8, z 39.2..48.8), the crown's spikes and the horns; the flue on the chest (x 5, z 13.5)
to its mouth at 24.2 where the game's fire burns.

Frame: Blender (x, y, z) = the game's (x, -z, y). Below 1 m every form goes straight down from its outline there, flaring out
(0.32 m a metre below 1.5 m), as a body sunk in its own scree: the land under it (the_sleeper.gd SITE) lies 2.5 m over to 5.5 m
under the datum, and a rounded underside stood in the air wherever it fell away. Cut flat at -9, the faces under -7.6 dropped.
"""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quad_sdf as Q
import r37_west as W
import reach_west_lib as L

VOX = 0.3                         # the sculpt's voxel (m)
BOT = -9.0                        # the cut under the datum
DROP = -7.6                       # faces wholly under this are dropped
SKIRT_Y = 1.0                     # below this a form keeps the outline it has here
FLARE_Y = 1.5                     # below this every form flares out into the land...
FLARE = 0.32                      # ...by this much a metre
HEART = np.array([3.5, 8.0, 17.0], dtype=np.float32)
RENDER_TRIS = 110000              # the body's budget after decimation
COL_TRIS = 16000                  # the collision's


# ------------------------------------------------------------------------------------------------- the field
class Body(Q.Field):
    """quad_sdf's Field with the land's flare (every add swollen below FLARE_Y), then the carves, then the cut at BOT."""
    PAD = 3.6

    def bounds(self, pad=0.05):
        lo, hi = super().bounds(pad)
        lo = lo - np.array([self.PAD, 0.0, self.PAD], dtype=np.float32)
        hi = hi + np.array([self.PAD, 0.0, self.PAD], dtype=np.float32)
        lo[1] = BOT - 1.0
        return lo, hi

    def _sel(self, lo, hi, pad):
        out = []
        up = np.array([-1e9, SKIRT_Y, -1e9], dtype=np.float32)
        for o in self.ops:
            add = o.kind == "add"
            p = pad + (self.PAD if add else 0.0)
            if np.all(o.prim.hi + o.k * 0.5 + p >= (np.maximum(lo, up) if add else lo)) and np.all(o.prim.lo - o.k * 0.5 - p <= (np.maximum(hi, up) if add else hi)):
                out.append(o)
        return out

    def eval(self, P, ops=None):
        ops = self.ops if ops is None else ops
        d = np.full(len(P), 1e3, dtype=np.float32)
        Ps = np.stack([P[:, 0], np.maximum(P[:, 1], SKIRT_Y), P[:, 2]], 1)
        for o in ops:
            if o.kind == "add":
                d = Q.smin(d, o.prim(Ps), o.k)
        d = d - np.clip(FLARE_Y - P[:, 1], 0.0, None) * FLARE
        for o in ops:
            if o.kind == "sub":
                d = Q.smax(d, -o.prim(P), o.k)
        return np.maximum(d, BOT - P[:, 1])


def rc(F, a, b, ra, rb, k, flat=1.0, n=(1, 0, 0)):
    return F.add(Q.RoundCone(a, b, ra, rb, flat, n), k)


def chain(F, pts, radii, k):
    for i in range(len(pts) - 1):
        F.add(Q.RoundCone(pts[i], pts[i + 1], radii[i], radii[i + 1]), k)


def legs(F):
    for s in (-1.0, 1.0):
        xc = s * 5.3
        # the sabaton, toe up, splayed out a little; the toe cap; the heel and ankle
        F.add(Q.Box((xc, 3.6, -41.2), (3.4, 4.6, 2.3), 1.6, (-0.22, 0.0, -s * 0.14)), 1.0)
        F.add(Q.Ell((xc + s * 0.7, 7.5, -42.2), (3.0, 1.5, 2.1), (-0.3, 0.0, 0.0)), 1.0)
        F.add(Q.Ell((xc, 2.2, -37.6), (3.4, 3.0, 3.0)), 1.4)
        # the sole's plate, its heel and tread (the sole faces the feet's end), the lames over the toe
        F.add(Q.Box((xc, 3.4, -43.5), (3.5, 4.7, 0.4), 0.3, (-0.22, 0.0, -s * 0.14)), 0.3)
        F.add(Q.Box((xc, 0.6, -43.4), (2.9, 1.5, 0.9), 0.6), 0.4)
        for ty in (3.4, 5.8):
            F.add(Q.Box((xc + s * 0.3 * (ty - 3.0) * 0.14, ty, -44.2 + 0.22 * (ty - 3.4)), (3.0, 0.35, 0.35), 0.25, (-0.22, 0.0, -s * 0.14)), 0.2)
        for j, tz in enumerate((-39.6, -41.0, -42.3)):
            rc(F, (xc - 3.2, 7.2 - 0.4 * j, tz), (xc + 3.2, 7.2 - 0.4 * j, tz), 0.55, 0.55, 0.5)
        # the greave, the knee cop, the cuisse
        rc(F, (xc, 1.0, -36.5), (xc, 1.3, -23.6), 3.3, 3.7, 1.2)
        F.add(Q.Ell((xc, 3.4, -22.2), (3.9, 3.7, 3.2)), 1.0)
        F.add(Q.Ell((xc + s * 0.4, 6.2, -22.6), (1.6, 1.0, 1.9)), 0.6)                  # the cop's boss
        rc(F, (xc, 2.4, -21.0), (xc * 0.92, 2.8, -9.5), 4.0, 4.6, 1.5)
    # the hips' fauld, the belt and its studs and buckle
    F.add(Q.Box((0.0, 2.8, -5.0), (10.8, 5.4, 5.4), 4.2), 2.0)
    F.add(Q.Ell((0.0, 2.6, -5.2), (11.4, 5.2, 6.4)), 2.0)
    F.add(Q.Box((0.0, 8.15, -4.0), (10.9, 0.65, 2.0), 0.55), 0.35)
    for i in range(8):
        bx = -9.1 + 2.6 * i
        if abs(bx) > 1.6:
            F.add(Q.Ell((bx, 8.8, -4.0), (0.5, 0.35, 0.8)), 0.15)
    F.add(Q.Box((0.0, 8.75, -4.0), (1.7, 0.45, 1.7), 0.4), 0.25)


def torso(F):
    F.add(Q.Box((0.0, 3.5, 0.0), (10.0, 6.3, 3.0), 3.0), 2.5)                          # the waist
    F.add(Q.Box((0.0, 4.0, 14.0), (11.4, 7.0, 14.0), 4.5), 2.0)                        # the breastplate: deck at 11
    F.add(Q.Ell((0.0, 3.5, 14.0), (12.2, 6.0, 14.6)), 2.5)                            # its barrel
    # the rolled edges of the plate down the flanks (low, under the deck's edge)
    for s in (-1.0, 1.0):
        rc(F, (s * 10.6, 7.6, 2.5), (s * 10.6, 7.6, 25.5), 0.75, 0.75, 0.5)
    # the flue: a rough stack over the heart, its crown's lip and its mouth (carved in carves())
    rc(F, (5.0, 10.0, 13.5), (5.0, 23.0, 13.5), 2.05, 1.35, 1.2)
    F.add(Q.Ell((5.0, 23.9, 13.5), (1.9, 0.7, 1.9)), 0.4)
    for y, r in ((14.5, 2.0), (18.8, 1.75)):
        F.add(Q.Ell((5.0, y, 13.5), (r, 0.45, r)), 0.3)                                # banded courses


def arms(F):
    # --- the right arm, out across the heather: pauldron (the shoulder deck at 11) -> elbow's steps -> vambrace (the bridge at 9) -> hand
    F.add(Q.Box((14.5, 4.5, 22.0), (4.2, 6.5, 5.2), 3.2), 2.0)
    F.add(Q.Ell((15.2, 5.0, 22.0), (4.6, 5.6, 6.0)), 1.6)
    F.add(Q.Box((10.5, 5.5, 22.0), (3.0, 5.5, 4.0), 1.0), 1.5)                          # the shoulder joins the chest's deck
    rc(F, (18.5, 3.5, 22.2), (22.0, 3.6, 22.2), 4.4, 4.3, 1.5)
    F.add(Q.Ell((21.0, 4.0, 22.2), (3.6, 4.3, 4.0)), 1.5)
    for i in range(6):                                                                 # the kit's flight 18 -> 23, 11 -> 9
        top = 11.0 - 2.0 * (i + 1) / 6.0
        cx = 18.0 + (i + 0.5) * 5.0 / 6.0
        F.add(Q.Box((cx, (3.0 + top) * 0.5, 22.25), (0.47, (top - 3.0) * 0.5, 2.5), 0.12), 0.12)
    F.add(Q.Box((28.6, 4.4, 22.25), (6.2, 4.6, 3.9), 3.0), 1.5)
    rc(F, (23.0, 3.0, 22.25), (34.0, 3.0, 22.25), 4.5, 4.1, 1.5)
    for z in (18.9, 25.6):
        rc(F, (22.9, 9.2, z), (34.3, 9.2, z), 0.55, 0.55, 0.3)                         # the vambrace's flanges: the bridge's rails
    F.add(Q.Ell((34.4, 4.5, 22.2), (2.6, 4.0, 4.7)), 1.2)
    F.add(Q.Ell((40.2, 4.4, 22.0), (7.0, 4.8, 8.6)), 1.6)                              # the palm, its top at 9
    F.add(Q.Box((40.2, 7.6, 22.0), (5.0, 1.4, 6.5), 1.0), 1.6)
    for i in range(4):
        fz = 16.1 + 4.4 * i
        up = 0.5 * (i % 2)
        pts = [(45.8, 7.2, fz), (49.6, 9.3, fz), (51.2, 12.3 + up, fz), (49.2, 13.9 + up, fz)]
        chain(F, pts, [1.75, 1.55, 1.35, 1.0], 0.4)
    chain(F, [(36.0, 6.0, 14.5), (38.0, 8.0, 11.3), (41.5, 10.4, 11.4), (43.6, 11.0, 13.4)], [1.9, 1.7, 1.4, 1.1], 0.5)
    F.add(Q.Ell((41.0, 9.55, 22.0), (2.4, 0.95, 2.4)), 0.3)                            # the stone bowl (hollowed in carves())
    # --- the left arm, down along the flank, the hand flat on the land beside the hip, its fingers dug in
    F.add(Q.Ell((-15.6, 3.6, 22.5), (4.2, 6.0, 5.4)), 1.6)
    rc(F, (-15.9, 2.8, 21.0), (-16.1, 2.6, 7.5), 3.2, 2.9, 1.2)
    F.add(Q.Ell((-16.1, 3.0, 6.5), (3.1, 3.4, 2.9)), 1.0)
    rc(F, (-16.1, 2.6, 5.5), (-15.7, 2.3, -6.5), 2.9, 2.6, 1.0)
    F.add(Q.Box((-15.5, 1.0, -10.0), (2.9, 1.8, 3.0), 1.2), 1.0)
    for i in range(4):
        dx = (i - 1.5) * 1.45
        chain(F, [(-15.5 + dx, 1.4, -12.4), (-15.5 + dx * 1.2, 1.1, -14.6), (-15.5 + dx * 1.35, -0.2, -16.0 - 0.5 * (i % 2))],
              [0.78, 0.66, 0.5], 0.3)
    chain(F, [(-13.2, 1.5, -8.6), (-12.0, 1.0, -11.2), (-11.6, -0.1, -12.6)], [0.85, 0.7, 0.5], 0.3)


def helm_y(x, z):
    """The helm's egg surface over (x, z) (6 + 8.2 * ...), for seating the crown and the horns on it."""
    q = 1.0 - (x / 8.0) ** 2 - ((z - 44.5) / 8.8) ** 2
    return 6.0 + 8.2 * math.sqrt(max(q, 0.0))


def head(F):
    F.add(Q.Box((0.0, 4.2, 32.0), (5.8, 6.8, 4.6), 3.2), 2.0)                           # the gorget at 11
    F.add(Q.Ell((0.0, 4.4, 32.0), (6.8, 5.6, 4.4)), 1.5)
    F.add(Q.Ell((0.0, 6.0, 44.5), (8.0, 8.2, 8.8)), 2.2)                                # the great helm, face up
    F.add(Q.Box((0.0, 13.0, 44.0), (5.0, 1.2, 5.0), 0.8), 2.2)                          # its face plate, at 14.2
    for i in range(9):                                                                 # the chin's steps (the kit's flight 28.5 -> 35)
        top = 11.0 + 3.2 * (i + 1) / 9.0
        cz = 28.5 + (i + 0.5) * 6.5 / 9.0
        F.add(Q.Box((0.0, (8.0 + top) * 0.5, cz), (1.6, (top - 8.0) * 0.5, 0.4), 0.1), 0.12)
    F.add(Q.Box((0.0, 11.1, 37.3), (1.6, 3.1, 2.3), 0.1), 0.15)                         # the landing onto the face
    F.add(Q.Box((0.0, 14.55, 43.2), (0.9, 0.9, 3.2), 0.6), 0.5)                         # the nose ridge
    # the face plate's brim, and a row of rivets over the helm's back
    chain(F, [(-5.7, 12.9, 38.6), (-5.7, 12.9, 49.4), (5.7, 12.9, 49.4), (5.7, 12.9, 38.6)], [0.5, 0.5, 0.5, 0.5], 0.4)
    for x in np.linspace(-4.0, 4.0, 5):
        F.add(Q.Ell((x, helm_y(x, 51.6), 51.6), (0.42, 0.42, 0.42)), 0.12)
    for s in (-1.0, 1.0):
        F.add(Q.Ell((s * 3.6, 14.45, 41.9), (2.4, 0.5, 0.6)), 0.4)                      # the brow over each eye
        F.add(Q.Ell((s * 5.6, 12.4, 44.0), (1.0, 1.6, 4.6)), 1.0)                       # the visor's cheek
    # the crown: nine spikes rising from the helm's crown, round its far end; the two horns sweeping out and up
    for i in range(9):
        a = math.pi * (0.12 + 0.76 * i / 8.0)
        bx, bz = math.cos(a) * 5.8, 49.6 - math.sin(a) * 2.6
        base = (bx, helm_y(bx, bz) - 0.7, bz)
        h = 5.0 + 3.0 * abs(math.sin(i * 1.7)) + (3.0 if i % 2 == 0 else 0.0)
        tip = (bx + math.cos(a) * 1.3, base[1] + 1.2 + h, bz + 1.2)
        mid = (bx + math.cos(a) * 0.5, base[1] + 0.6 + h * 0.55, bz + 0.4)
        chain(F, [base, mid, tip], [1.0, 0.62, 0.22], 0.5)
    for s in (-1.0, 1.0):
        hb = (s * 6.6, helm_y(6.6, 42.0) - 0.6, 42.0)
        chain(F, [hb, (s * 9.8, hb[1] + 1.4, 42.4), (s * 12.4, hb[1] + 3.6, 43.2), (s * 14.0, hb[1] + 6.6, 44.0), (s * 14.6, hb[1] + 9.8, 44.4)],
              [1.8, 1.5, 1.15, 0.72, 0.25], 0.5)


def carves(F):
    F.sub(Q.Box((0.0, 4.9, 13.5), (9.0, 5.1, 12.5), 0.4), 0.3)                         # the heart-hall
    F.sub(Q.Box((-4.45, 10.5, 7.4), (2.6, 1.8, 4.6), 0.3), 0.3)                         # the stair's well through the deck
    for (x, z, r) in ((-3.0, 16.5, 1.5), (5.0, 19.5, 1.5), (1.0, 24.4, 1.15)):         # the oculi
        F.sub(Q.RoundCone((x, 8.5, z), (x, 13.0, z), r, r), 0.25)
    # the wound in the east flank: ragged, and the scree cleared in front of it for the stair from the ground
    F.sub(Q.Box((11.0, 2.2, 8.5), (2.6, 2.4, 2.5), 0.3), 0.3)
    for c, r in (((11.0, 4.6, 7.0), (1.5, 1.0, 1.4)), ((11.0, 4.3, 10.3), (1.4, 1.2, 1.2)), ((11.5, 2.0, 5.7), (1.2, 1.6, 0.9)),
                 ((11.5, 1.4, 11.4), (1.2, 1.4, 0.9)), ((10.6, 5.0, 8.8), (1.0, 0.8, 1.1))):
        F.sub(Q.Ell(c, r), 0.3)
    F.sub(Q.Box((16.0, 2.6, 8.5), (4.0, 3.0, 1.8), 0.3), 0.4)
    F.sub(Q.Box((18.0, -3.0, 8.5), (5.2, 3.4, 1.8), 0.3), 0.3)                          # and under it, as it goes down from x 12.8
    # the lit slits through the flanks, y 5.4 .. 8 (the game's lit panes, 5.2 .. 8.2, stand in them)
    for wz in (3.0, 9.5, 16.0, 22.5):
        F.sub(Q.Box((-10.6, 6.7, wz), (2.4, 1.3, 0.45), 0.1), 0.1)
    for wz in (3.0, 16.0):
        F.sub(Q.Box((10.3, 6.7, wz), (1.9, 1.3, 0.45), 0.1), 0.1)
    # the eye sockets, the visor's breaths, the flue's mouth, the bowl in the hand
    for s in (-1.0, 1.0):
        F.sub(Q.Ell((s * 3.6, 14.45, 44.0), (1.7, 0.75, 0.9)), 0.3)
        F.sub(Q.Box((s * 2.9, 14.3, 40.0), (1.0, 0.45, 0.3), 0.12), 0.12)
        F.sub(Q.Box((s * 2.9, 14.3, 40.9), (0.8, 0.45, 0.25), 0.12), 0.12)
    F.sub(Q.Ell((5.0, 24.8, 13.5), (1.15, 0.6, 1.15)), 0.2)
    F.sub(Q.Ell((41.0, 10.35, 22.0), (1.95, 0.7, 1.95)), 0.2)


# ------------------------------------------------------------------------------------------------- the surface
def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def ell_in(P, c, r):
    return np.sqrt((((P - np.asarray(c, dtype=np.float32)) / np.asarray(r, dtype=np.float32)) ** 2).sum(1))


# the joints' seams: (centre, axis, reach, half width, heat)
RINGS = []
for _s in (-1.0, 1.0):
    _x = _s * 5.3
    RINGS += [((_x, 2.0, -35.3), (0, 0, 1), 6.0, 0.34, 0.5), ((_x, 3.0, -24.9), (0, 0, 1), 6.0, 0.3, 0.55),
              ((_x * 0.93, 3.0, -10.4), (0, 0, 1), 7.0, 0.32, 0.65)]
for _i in range(4):
    _fz = 16.1 + 4.4 * _i
    _u = 0.5 * (_i % 2)
    RINGS += [((47.7, 8.25, _fz), (0.875, 0.484, 0), 2.4, 0.16, 0.55), ((50.4, 10.8 + 0.5 * _u, _fz), (0.47, 0.88, 0), 2.1, 0.15, 0.55)]
RINGS += [((0.0, 4.0, 0.6), (0, 0, 1), 13.0, 0.42, 0.85), ((0.0, 6.0, -6.4), (0, 0, 1), 12.5, 0.24, 0.7),
          ((0.0, 6.0, -1.6), (0, 0, 1), 12.5, 0.24, 0.72), ((0.0, 5.0, 27.6), (0, 0, 1), 7.5, 0.4, 0.9),
          ((0.0, 7.0, 36.7), (0, 0, 1), 9.5, 0.34, 0.8),
          ((18.7, 4.0, 22.2), (1, 0, 0), 6.5, 0.34, 0.8), ((23.4, 4.0, 22.2), (1, 0, 0), 6.0, 0.3, 0.7),
          ((34.5, 4.4, 22.2), (1, 0, 0), 6.0, 0.34, 0.66),
          ((-15.8, 3.0, 17.4), (0, 0, 1), 5.8, 0.32, 0.75), ((-16.1, 3.0, 4.6), (0, 0, 1), 5.0, 0.3, 0.6),
          ((-16.0, 3.0, 8.4), (0, 0, 1), 5.0, 0.26, 0.6), ((-15.6, 2.2, -6.8), (0, 0, 1), 4.6, 0.3, 0.5)]


def vor_ids(P, freq, seed, chunk=120000):
    """Cellular noise: F1, F2 (cell units) and the integer ids of the two nearest cells."""
    out = [np.empty(len(P), dtype=np.float32) for _ in range(2)] + [np.empty(len(P), dtype=np.int64) for _ in range(2)]
    for s0 in range(0, len(P), chunk):
        q = P[s0:s0 + chunk] * freq
        i = np.floor(q).astype(np.int64)
        d1 = np.full(len(q), 9.0, dtype=np.float32)
        d2 = np.full(len(q), 9.0, dtype=np.float32)
        k1 = np.zeros(len(q), dtype=np.int64)
        k2 = np.zeros(len(q), dtype=np.int64)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    c = i + np.array([dx, dy, dz])
                    jit = np.stack([Q._hash3(c[:, 0], c[:, 1], c[:, 2], seed + 31 * k) for k in range(3)], 1)
                    dd = np.sqrt(((c + jit - q) ** 2).sum(1)).astype(np.float32)
                    cid = (c[:, 0] * 73856093) ^ (c[:, 1] * 19349663) ^ (c[:, 2] * 83492791)
                    m1 = dd < d1
                    m2 = (~m1) & (dd < d2)
                    d2 = np.where(m1, d1, np.where(m2, dd, d2))
                    k2 = np.where(m1, k1, np.where(m2, cid, k2))
                    d1 = np.where(m1, dd, d1)
                    k1 = np.where(m1, cid, k1)
        out[0][s0:s0 + chunk], out[1][s0:s0 + chunk], out[2][s0:s0 + chunk], out[3][s0:s0 + chunk] = d1, d2, k1, k2
    return out


def seams(P):
    """Each vertex's seam value (1 in a seam's middle, 0.5 at its edge, 0 off it) and heat."""
    n = len(P)
    a = np.zeros(n, dtype=np.float32)
    heat = np.zeros(n, dtype=np.float32)
    warp = np.stack([Q.fbm(P, 0.22, 3, s) for s in (3, 7, 11)], 1) - 0.5
    Pw = P + warp * 0.9
    for c, ax, reach, w, ht in RINGS:
        v = Pw - np.asarray(c, dtype=np.float32)
        nn = np.asarray(ax, dtype=np.float32)
        g = np.abs(v @ nn)
        rr = np.sqrt(np.maximum((v * v).sum(1) - g * g, 0.0))
        ww = w * (1.0 - smooth(reach * 0.82, reach, rr)) * (0.75 + 0.5 * Q.fbm(P, 0.4, 2, 19))
        aa = np.where(ww > 0.03, np.clip(1.0 - 0.5 * g / np.maximum(ww, 1e-4), 0.0, 1.0), 0.0)
        heat = np.maximum(heat, ht * smooth(0.25, 0.55, aa))
        a = np.maximum(a, aa)
    # the fissures: plate edges (cellular F2 - F1), warped, each edge between two plates kept or not by chance (most round the
    # heart, few far off), so they branch and stop as cracks do instead of closing into a net of cobbles
    cell = 5.5
    f1, f2, i1, i2 = vor_ids(Pw, 1.0 / cell, 23)
    e = (f2 - f1) * cell * 0.5
    dh = np.sqrt(((P - HEART) ** 2).sum(1))
    lo = np.minimum(i1, i2) & 0xFFFFF
    hi = np.maximum(i1, i2) & 0xFFFFF
    keep_p = Q._hash3(lo, hi, np.zeros_like(lo), 29)
    kf = 0.2 + 0.72 * (1.0 - smooth(6.0, 24.0, dh))
    ww = (0.1 + 0.26 * (1.0 - smooth(4.0, 22.0, dh))) * (0.5 + 1.0 * Q.fbm(P, 0.3, 2, 5)) * (keep_p < kf)
    aa = np.where(ww > 0.05, np.clip(1.0 - 0.5 * e / np.maximum(ww, 1e-4), 0.0, 1.0), 0.0)
    hf = 0.4 + 0.55 * (1.0 - smooth(5.0, 26.0, dh))
    heat = np.where(aa > a, np.maximum(heat, hf * smooth(0.25, 0.55, aa)), heat)
    a = np.maximum(a, aa)
    # the pools: the eyes, the visor's breaths, the flue's mouth, the bowl
    pools = []
    for s in (-1.0, 1.0):
        pools.append((ell_in(P, (s * 3.6, 14.45, 44.0), (1.85, 0.95, 1.05)) < 1.0, 0.95))
        pools.append((ell_in(P, (s * 2.9, 14.3, 40.45), (1.1, 0.6, 0.85)) < 1.0, 0.8))
    pools.append(((ell_in(P, (5.0, 24.8, 13.5), (1.3, 0.75, 1.3)) < 1.0) & (P[:, 1] < 24.55), 1.0))
    pools.append(((ell_in(P, (41.0, 10.35, 22.0), (2.05, 0.85, 2.05)) < 1.0) & (P[:, 1] < 10.2), 0.95))
    for msk, ht in pools:
        a = np.where(msk, 1.0, a)
        heat = np.where(msk, ht, heat)
    # none under the land, few at its edge; none round the wound (a door) or on the flanks' lit panes
    a = a * smooth(-0.5, 1.6, P[:, 1])
    a = np.where(ell_in(P, (11.0, 2.5, 8.5), (4.0, 4.0, 4.5)) < 1.0, 0.0, a)
    return a.astype(np.float32), np.clip(heat, 0.0, 1.0).astype(np.float32)


def displace(P, N, a):
    """The stone's form noise, chisel and scree; the seams grooved in with a crust lip."""
    big = (Q.fbm(P, 0.05, 3, 61) - 0.5) * 2.0
    fine = (Q.fbm(P, 0.38, 3, 67) - 0.5) * 2.0
    low = 1.0 - smooth(-1.0, 1.5, P[:, 1])
    hall = (np.abs(P[:, 0]) < 9.3) & (P[:, 1] < 10.3) & (P[:, 2] > 0.7) & (P[:, 2] < 26.3)
    deck = (N[:, 1] > 0.8) & (P[:, 1] > 8.5)
    amp = np.where(hall, 0.35, np.where(deck, 0.55, 1.0))
    dn = amp * (0.28 * big + 0.1 * fine) + low * 0.4 * (Q.fbm(P, 0.25, 3, 71) - 0.5) * 2.0
    flue = ell_in(P, (5.0, 17.0, 13.5), (2.6, 8.0, 2.6)) < 1.0
    dn = dn + np.where(flue, 0.25 * (Q.fbm(P, 0.6, 3, 73) - 0.5) * 2.0, 0.0)
    dn = dn - 0.45 * smooth(0.42, 0.8, a) + 0.08 * np.exp(-((a - 0.32) / 0.1) ** 2)
    return P + N * dn[:, None]


def tones(P, N, a, heat, ao):
    """The stone's weathering as vertex colour (multiplied on the hewn set's albedo)."""
    y = P[:, 1]
    v = 0.6 + 0.2 * Q.fbm(P, 0.09, 3, 81) + 0.1 * Q.fbm(P, 0.55, 2, 83)
    warm = Q.fbm(P, 0.03, 2, 85) - 0.5
    col = np.stack([v * (1.0 + 0.1 * warm), v * (1.0 + 0.02 * warm), v * (1.0 - 0.1 * warm)], 1)
    damp = 1.0 - 0.35 * (1.0 - smooth(-1.0, 3.0, y))
    col *= damp[:, None]
    # streaks down the steep faces
    st = smooth(0.45, 0.75, Q.fbm(np.stack([P[:, 0] * 1.4, P[:, 1] * 0.06, P[:, 2] * 1.4], 1), 1.0, 2, 87)) * (1.0 - np.abs(N[:, 1]))
    col *= (1.0 - 0.28 * st)[:, None]
    # moss on what faces the sky, thickest low and far from the heat; pale lichen in spots
    dh = np.sqrt(((P - HEART) ** 2).sum(1))
    moss = smooth(0.48, 0.66, Q.fbm(P, 0.12, 3, 89)) * np.clip(N[:, 1] * 1.4, 0.0, 1.0) * smooth(8.0, 22.0, dh)
    moss *= 0.5 + 0.5 * (1.0 - smooth(2.0, 12.0, y))
    moss = np.clip(moss * 0.75, 0.0, 0.75)
    col = col * (1.0 - moss[:, None]) + np.array([0.33, 0.42, 0.22], dtype=np.float32) * moss[:, None]
    lich = smooth(0.7, 0.8, Q.fbm(P, 0.9, 2, 91)) * 0.35
    col = col * (1.0 - lich[:, None]) + np.array([0.82, 0.8, 0.68], dtype=np.float32) * lich[:, None]
    # soot and scorch: dark round the seams and on the stone near the heart
    scorch = np.clip(0.75 * smooth(0.12, 0.48, a) + 0.35 * (1.0 - smooth(6.0, 18.0, dh)), 0.0, 0.85)
    col = col * (1.0 - scorch[:, None]) + np.array([0.09, 0.07, 0.065], dtype=np.float32) * scorch[:, None]
    col *= (0.45 + 0.55 * ao)[:, None]
    return np.clip(col, 0.0, 1.0).astype(np.float32)


def occlusion(D, origin, P, N):
    acc = np.zeros(len(P), dtype=np.float32)
    for dist, wt in ((0.6, 0.25), (1.4, 0.35), (2.6, 0.4)):
        q = (P + N * dist - origin) / VOX
        v, _ = Q._trilinear(D, q)
        acc += wt * np.clip(v / dist, 0.0, 1.0)
    return acc


# ------------------------------------------------------------------------------------------------- the asset
def build_field():
    F = Body()
    legs(F)
    torso(F)
    arms(F)
    head(F)
    carves(F)
    return F


def make_object(name, Pg, quads, rgba=None, uv=None):
    Pb = np.stack([Pg[:, 0], -Pg[:, 2], Pg[:, 1]], 1)
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(Pb))
    me.vertices.foreach_set("co", Pb.astype(np.float32).ravel())
    nq = len(quads)
    me.loops.add(nq * 4)
    me.loops.foreach_set("vertex_index", quads.astype(np.int32).ravel())
    me.polygons.add(nq)
    me.polygons.foreach_set("loop_start", (np.arange(nq, dtype=np.int32) * 4))
    me.update(calc_edges=True)
    me.validate(clean_customdata=False)
    if rgba is not None:
        ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
        ca.data.foreach_set("color", rgba.astype(np.float32).ravel())
        me.color_attributes.active_color = ca
        me.color_attributes.render_color_index = 0
    if uv is not None:
        ul = me.uv_layers.new(name="UVMap")
        vi = np.empty(len(me.loops), dtype=np.int32)
        me.loops.foreach_get("vertex_index", vi)
        ul.data.foreach_set("uv", uv[vi].astype(np.float32).ravel())
    me.shade_smooth() if hasattr(me, "shade_smooth") else [setattr(p, "use_smooth", True) for p in me.polygons]
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def decimate(ob, target, keep=None):
    cur = W.tris(ob)
    if cur <= target:
        return
    md = ob.modifiers.new("dec", 'DECIMATE')
    md.ratio = target / float(cur)
    if keep is not None:
        vg = ob.vertex_groups.new(name="keep")
        q = np.round(keep * 10.0).astype(int)
        for lvl in range(1, 11):
            idx = np.nonzero(q == lvl)[0].tolist()
            if idx:
                vg.add(idx, lvl / 10.0, 'REPLACE')
        md.vertex_group = "keep"
        md.invert_vertex_group = True                    # the group's weight protects (decimation acts on 1 - weight)
        md.vertex_group_factor = 6.0
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=md.name)
    ob.select_set(False)
    if keep is not None:
        ob.vertex_groups.clear()


def asset():
    W.reset()
    F = build_field()
    D, origin = Q.sample(F, VOX, 16)
    P, quads = Q.surface_nets(D, origin, VOX, relax=4)
    _, gr = Q._trilinear(D, (P - origin) / VOX)
    N = gr / np.maximum(np.linalg.norm(gr, axis=1, keepdims=True), 1e-6)
    # drop what lies wholly under the land
    keepq = (P[quads][:, :, 1] > DROP).any(1)
    quads = quads[keepq]
    used = np.unique(quads)
    remap = np.full(len(P), -1, dtype=np.int64)
    remap[used] = np.arange(len(used))
    P, N, quads = P[used], N[used], remap[quads]
    a, heat = seams(P)
    ao = occlusion(D, origin, P, N)
    P2 = displace(P, N, a)
    col = tones(P, N, a, heat, ao)
    rgba = np.concatenate([col, np.ones((len(col), 1), dtype=np.float32)], 1)
    uv = np.stack([a, heat], 1)
    print("SLEEPER sculpt: %d verts, %d quads; seams on %.1f%% of the verts" % (len(P2), len(quads), 100.0 * float((a > 0.5).mean())))
    body = make_object("Sleeper__body", P2, quads, rgba, uv)
    body.data.materials.append(W.make_mat("sleeper_body"))
    col_ob = make_object("Sleeper-colonly", P2, quads)
    keep = np.clip((a - 0.12) / 0.3, 0.0, 1.0) * np.clip((0.95 - a) / 0.3, 0.0, 1.0)
    decimate(body, RENDER_TRIS, keep)
    decimate(col_ob, COL_TRIS)
    objs = [body, col_ob]
    print("SLEEPER %d tris (render), %d (collision)" % (W.tris(body), W.tris(col_ob)))
    W.export(objs, os.path.join(W.MODELS, "wonder_sleeper.glb"), "sleeper")
    # the previews: the lava painted into a preview colour (the game's shader draws it from the UV)
    me = body.data
    n = len(me.vertices)
    uvd = np.empty(len(me.loops) * 2, dtype=np.float32)
    me.uv_layers["UVMap"].data.foreach_get("uv", uvd)
    vi = np.empty(len(me.loops), dtype=np.int32)
    me.loops.foreach_get("vertex_index", vi)
    av = np.zeros(n, dtype=np.float32)
    hv = np.zeros(n, dtype=np.float32)
    av[vi] = uvd[0::2]
    hv[vi] = uvd[1::2]
    cd = np.empty(n * 4, dtype=np.float32)
    me.color_attributes["Col"].data.foreach_get("color", cd)
    cd = cd.reshape(-1, 4)
    lava = smooth(0.47, 0.55, av)[:, None]
    hot = np.stack([np.ones(n), 0.18 + 0.5 * hv, 0.03 + 0.2 * hv * hv], 1).astype(np.float32)
    pc = cd[:, :3] * (1.0 - lava) + hot * lava
    pv = me.color_attributes.new("Preview", 'FLOAT_COLOR', 'POINT')
    pv.data.foreach_set("color", np.concatenate([pc, np.ones((n, 1), dtype=np.float32)], 1).ravel())
    me.color_attributes.active_color = pv
    me.color_attributes.render_color_index = list(me.color_attributes.keys()).index("Preview")
    W.preview(objs, "sleeper", [((80, 80, 50), (14, -4, 4), 26), ((-75, -10, 55), (10, -4, 6), 28),
                                ((22, -82, 32), (0, -44, 12), 32), ((28, 6, 30), (2, -16, 10), 26),
                                ((62, -6, 26), (40, -22, 8), 30), ((36, -8.5, 4), (11, -8.5, 3), 24),
                                ((0, 72, 14), (0, 38, 4), 30), ((14, -30, 46), (6, -14, 12), 22)])
    me.color_attributes.active_color = me.color_attributes["Col"]
    me.color_attributes.render_color_index = list(me.color_attributes.keys()).index("Col")
    L.bake_blend("wonder_sleeper")


asset()
