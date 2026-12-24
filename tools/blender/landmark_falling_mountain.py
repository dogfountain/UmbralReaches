"""THE FALLING MOUNTAIN's cliff (core/world/realm/landmarks/falling_mountain.gd; Luke, 24 Nov; modelled 29 Nov): the wall the
Sorrow falls down in two stages into the plunge pool, the path up beside it, the walk behind the lower fall and the lookout cave.

  tools/blender/run.sh landmark_falling_mountain.py

  art/models/landmarks/falling_mountain.glb       `Cliff__rock` (one fused mass; the game draws it with RockKit's mossy granite),
                                                  the stair's treads and the flags (`__hewn`), the glowing moss (`moss__glow`);
                                                  collision `falling_mountain-colonly` (the walks) and `Cliff-colonly` (the rock)
  art/models/landmarks/falling_mountain_far.glb   the cliff as a few hundred triangles, at the file's root

Frame (falling_mountain.gd's header): origin at the pool's middle on the water line, local -Z toward the cliff, +X to the right of
someone facing it, +Y up; Blender (x, y, z) = (x, -z, y). The faces stand 0.5 m behind FallWater's curtains:
  the lower wall   leans back 18 degrees: z -12.4 at the water to -19.5 at the shelf (y 23), 52 m wide
  the shelf        y 23, its front edge (z -19.5) where the lower fall pours; behind the upper fall a grotto (y 23..27, z to -23.5,
                   x -8..8): the walk behind the water (LEDGE_BACK (0, 23.4, -20.6) is on it)
  the upper wall   leans back 11 degrees: z -20.3 at y 23 to -24.5 at the lip (y 45); a V cleft from the lip to the shoulders (y 62)
  the east terraces  four steps of rock (tops 6.35, 11.9, 17.45, 23) with a flight along each riser, alternately east and west: the
                   path from the pool's east bank (x 11, z -7) to the shelf's east end (x 11, z -18), then west behind the water.
                   (The header's "switchbacks up the east wall" as ledges on one face would run each flight under the one above;
                   terraces give every flight its own riser, and the ledges were what read best on the Moonbridge, 29 Nov.)
  the cave path    from the grotto's west end a flight west along the upper wall to a west terrace (y 28.8), then a stair cut north
                   into the rock to y 33 and a passage east into the lookout cave: floor y 33, x -16..-7, z -31.5..-21.7, its mouth
                   on the face beside the upper fall (falling_mountain.gd CAVE_*)
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import rift_lib as R
import hero_rock_lib as HR
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.join(R.MODELS, "landmarks")
RND = random.Random(4101)
FOOT = -5.0                                        # the rock's feet, under the land (the pool's bed is at -2)

# --- the faces ----------------------------------------------------------------------------------------------------------
LOW_LEAN, UP_LEAN = 18.0, 11.0                     # degrees back from upright
SHELF_Y, SHELF_Z = 23.0, -19.5                     # the shelf's top and its front edge (the lower fall pours from it)
LIP_Y, CREST_Y = 45.0, 62.0
PEAK_Y = 84.0                                      # the true peak behind the cleft (30 Nov, the assets audit ART-1: the brief's 70-90 m)


def low_face_z(y):
    return -12.4 - math.tan(math.radians(LOW_LEAN)) * (y - 0.6)


def up_face_z(y):
    return -20.3 - math.tan(math.radians(UP_LEAN)) * (y - SHELF_Y)


GROTTO = (-8.0, SHELF_Y, -23.5, 8.0, 27.0, SHELF_Z)          # x0 y0 z0 x1 y1 z1: the hollow behind the upper fall's foot
CAVE = (-16.0, 33.0, -31.5, -7.0, 37.0, -21.7)
# --- the path (game frame) ----------------------------------------------------------------------------------------------
IN, OUT_ = 0.3, 1.4                                # a tread reaches this far into the rock behind it, and this far out
LANE = (OUT_ - IN) / 2
HALF_W = (OUT_ + IN) / 2
BANK_Y = 0.8
TER_TOP = [BANK_Y + (SHELF_Y - BANK_Y) * k / 4.0 for k in range(1, 5)]       # 6.35, 11.9, 17.45, 23.0
TER_FRONT = [-7.5, -11.5, -15.0, -18.5]                                      # each terrace's riser (its front face, z)
TER_X = [(9.5, 25.0), (9.5, 24.0), (9.0, 23.0), (6.0, 22.0)]
N_ST = 19
W_TER = (-27.0, -26.0, -17.5, -16.0, 28.8)          # x0 z0 x1 z1 top: the west terrace the cave path turns on
SLOT_X = -21.0                                     # the stair cut north into the rock, up to the cave's level


def flights():
    """[((ax, az), (bx, bz), y0, y1)]: each flight's walk centre line, bottom to top. The east terraces' four, then the cave path's
    flight west along the upper wall; the slot's flight is apart (slot())."""
    out = []
    y0 = BANK_Y
    for k in range(4):
        z = TER_FRONT[k] + LANE
        a, b = (11.0, z), (23.0, z)
        if k % 2:
            a, b = b, a
        out.append((a, b, y0, TER_TOP[k]))
        y0 = TER_TOP[k]
    zf = up_face_z(W_TER[4]) + LANE + 0.55          # off the face at the flight's top (the wall leans back as it rises)
    out.append(((-6.0, zf), (-18.0, zf), SHELF_Y, W_TER[4]))
    return out


def slot():
    """The cut stair: from the west terrace north into the rock up to the cave's floor."""
    z0 = up_face_z(W_TER[4]) + 0.4
    return ((SLOT_X, z0), (SLOT_X, -31.0), W_TER[4], CAVE[1])


def _frame(a, b, y0, y1):
    dx, dz = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dx, dz)
    ux, uz = dx / ln, dz / ln
    return math.degrees(math.atan2(-dz, dx)), math.degrees(math.atan2(y1 - y0, ln)), ln, (ux, uz)


def _out_normal(k):
    """The side a flight's open edge faces: +Z for the terraces' flights and the cave path's (the faces all look at the pool)."""
    return (0.0, 1.0)


# --- the rock -----------------------------------------------------------------------------------------------------------
def _leaning_wall(x0, x1, y0, y1, face_z_at, lean, depth):
    """A box whose front face runs along face_z_at(y) from y0 to y1 (leaning back `lean` degrees), `depth` deep."""
    r = math.radians(lean)
    ym = (y0 + y1) / 2
    zf = face_z_at(ym)
    ln = (y1 - y0) / math.cos(r)
    # rift_lib: +roll tilts the box's top toward game +z; the front face's normal is (0, sin r, cos r) for roll -lean
    cy = ym - depth / 2 * math.sin(r)
    cz = zf - depth / 2 * math.cos(r)
    return (((x0 + x1) / 2, cy, cz), ((x1 - x0) / 2, ln / 2, depth / 2), 0.0, 0.0, -lean)


def rock():
    blocks = [
        _leaning_wall(-27.0, 27.0, FOOT, SHELF_Y - 0.6, low_face_z, LOW_LEAN, 12.0),      # (its top rises backward: under the shelf)
        # the shelf: level at 23 from its front edge back into the upper wall
        ((-5.0, (SHELF_Y + 12.0) / 2, SHELF_Z - 6.0), (21.0, (SHELF_Y - 12.0) / 2, 6.0), 0.0, 0.0, 0.0),
        _leaning_wall(-15.0, 15.0, SHELF_Y - 1.0, CREST_Y, up_face_z, UP_LEAN, 15.0),
        _leaning_wall(-23.0, -13.0, SHELF_Y - 1.0, 53.0, up_face_z, UP_LEAN, 13.0),        # the shoulders step down either side
        _leaning_wall(13.0, 23.0, SHELF_Y - 1.0, 50.0, up_face_z, UP_LEAN, 13.0),
        # the mass behind, stepping down into the ridge the land raises behind the pool
        ((0.0, 44.0, -44.0), (14.0, 18.0, 9.0), 0.0, 0.0, 0.0),
        ((-4.0, 24.0, -54.0), (19.0, 26.0, 8.0), 6.0, 0.0, 0.0),
        # the PEAK behind the cleft (30 Nov, the assets audit ART-1: the crest stopped at 62 m, shoulders and a V cleft, a block not a
        # mountain): a tapering stack turned off the map's axes, to PEAK_Y, with a spur either side, so the road sees a triangle
        ((-2.0, 57.0, -50.0), (12.0, 15.0, 9.0), 18.0, 0.0, 0.0),
        ((-4.0, 68.0, -54.0), (8.0, 12.0, 7.0), -12.0, 0.0, 6.0),
        ((-5.5, PEAK_Y - 8.0, -55.5), (4.5, 8.0, 4.5), 30.0, 4.0, -5.0),
        ((10.0, 54.0, -48.0), (8.0, 10.0, 7.0), -25.0, 0.0, 8.0),
        ((-17.0, 52.0, -51.0), (9.0, 10.0, 8.0), 20.0, 0.0, -7.0),
        # the shelf's lip broken (ART-15: one straight edge): fallen chunks proud of the lower wall under it, clear of the lower fall
        # (|x| > 8: STAGE2 is 9 m wide at the lip) and under the flags and treads (tops below the shelf's 23)
        ((-23.5, 21.6, SHELF_Z + 0.4), (2.2, 1.2, 1.4), 14.0, 9.0, -6.0),
        ((-18.0, 21.9, SHELF_Z + 0.7), (1.6, 0.9, 1.2), -21.0, -7.0, 5.0),
        ((-12.4, 21.2, SHELF_Z + 0.9), (1.9, 1.5, 1.3), 33.0, 6.0, 8.0),
        ((13.5, 21.7, SHELF_Z + 0.6), (1.7, 1.0, 1.2), -12.0, -8.0, -4.0),
        ((-9.4, 20.4, SHELF_Z + 1.4), (1.0, 0.9, 0.9), 47.0, 12.0, 10.0),
        # the west side: a low buttress by the water, the terrace the cave path turns on
        ((-17.5, (FOOT + 15.0) / 2, -18.0), (8.5, (15.0 - FOOT) / 2, 8.0), -8.0, 0.0, 0.0),
        (((W_TER[0] + W_TER[2]) / 2, (FOOT + W_TER[4]) / 2, (W_TER[1] + W_TER[3]) / 2),
         ((W_TER[2] - W_TER[0]) / 2, (W_TER[4] - FOOT) / 2, (W_TER[3] - W_TER[1]) / 2), 4.0, 0.0, 0.0),
    ]
    # the east terraces, each from its riser back into the wall
    for k in range(4):
        x0, x1 = TER_X[k]
        zb = -27.0
        blocks.append((((x0 + x1) / 2, (FOOT + TER_TOP[k]) / 2, (TER_FRONT[k] + zb) / 2),
                       ((x1 - x0) / 2, (TER_TOP[k] - FOOT) / 2, abs(TER_FRONT[k] - zb) / 2), 0.0, 0.0, 0.0))
    blocks += ledges()
    # the V cleft from the lip (0, 45) to the shoulders (+-9, 62): six level steps, widening as they rise (the remesh and the
    # roughening round them into one notch; a tilted slab per side would cut past the far line below its middle)
    cuts = []
    # (they reach back to z -48 only: the peak behind stands whole over the notch)
    for i in range(6):
        yb = LIP_Y + i * (CREST_Y - LIP_Y) / 6.0
        w = 1.6 + 9.0 * (yb - LIP_Y) / (CREST_Y - LIP_Y)
        cuts.append(((0.0, (yb + 72.0) / 2, -27.0), (w, (72.0 - yb) / 2, 21.0)))
    # the channel the river comes down to the lip in
    cuts.append(((0.0, LIP_Y + 3.0, -36.0), (2.6, 3.0, 12.0), 0.0, 0.0, 0.0))
    # the grotto behind the upper fall's foot, the cave, the passage to it, the stair cut up to it
    x0, y0, z0, x1, y1, z1 = GROTTO
    cuts.append((((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), ((x1 - x0) / 2, (y1 - y0) / 2, abs(z1 - z0) / 2)))
    x0, y0, z0, x1, y1, z1 = CAVE
    cuts.append((((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2 + 0.5), ((x1 - x0) / 2, (y1 - y0) / 2, abs(z1 - z0) / 2 + 0.5)))
    cuts.append((((SLOT_X - 0.9 + x0) / 2, CAVE[1] + 1.6, -31.3), ((x0 - SLOT_X + 0.9) / 2 + 0.3, 1.6, 1.3)))
    a, b, ya, yb = slot()
    yaw, pitch, ln, _u = _frame(a, b, ya, yb)
    k = 1.0 / math.cos(math.radians(pitch))
    cuts.append(((SLOT_X, (ya + yb) / 2 + 1.35 * k, (a[1] + b[1]) / 2), (ln / 2 + 0.8, 1.75, HALF_W), yaw, pitch, 0.0))
    keep = [((GROTTO[0], SHELF_Y - 0.4, GROTTO[2]), (GROTTO[3], GROTTO[4], GROTTO[5])),
            ((CAVE[0], CAVE[1] - 0.4, CAVE[2]), (CAVE[3], CAVE[4], CAVE[5])),
            ((SLOT_X - 1.0, CAVE[1] - 0.4, -32.6), (CAVE[0], CAVE[1] + 3.0, -30.0))]
    for k_ in range(4):
        x0, x1 = TER_X[k_]
        keep.append(((x0, TER_TOP[k_] - 0.4, TER_FRONT[k_]), (x1, TER_TOP[k_] + 3.0, TER_FRONT[k_ + 1] if k_ < 3 else up_face_z(SHELF_Y))))
    keep.append(((W_TER[0], W_TER[4] - 0.4, W_TER[1]), (W_TER[2], W_TER[4] + 3.0, W_TER[3])))
    return blocks, cuts, keep


def ledges():
    """The rock under each flight that is not on a terrace's top already: a rib (top just under the treads) and a kerb."""
    out = []
    for i, (a, b, y0, y1) in enumerate(flights()):
        yaw, pitch, ln, (ux, uz) = _frame(a, b, y0, y1)
        nx, nz = _out_normal(i)
        p = math.radians(pitch)
        run = ln / N_ST
        rise = (y1 - y0) / N_ST
        top0 = y0 + rise - 0.6
        inner = IN + (0.9 if i == 4 else 0.5)       # the cave path's flight: its rib reaches the leaning wall at the top too
        # the rib reaches down to the terrace (or shelf) the flight starts from: a ramp of rock, never a ledge over air
        for (k_in, k_out, over, ht) in ((-inner, OUT_ + 0.35, 0.0, 2.7), (OUT_, OUT_ + 0.35, 0.5 + 0.7 + 0.1, 0.45)):
            top = top0 + math.tan(p) * ln / 2 + over
            cy = top - ht / math.cos(p)
            off = (k_in + k_out) / 2 - LANE
            out.append((((a[0] + b[0]) / 2 + nx * off, cy, (a[1] + b[1]) / 2 + nz * off),
                        (ln / 2 + (1.0 if over == 0.0 else 0.0) + run * 0.5, ht, (k_out - k_in) / 2), yaw, pitch, 0.0))
    return out


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-6)))
    return (p - (a + ab * t)).length


def calm(g):
    p = Vector(g)
    for (a, b, y0, y1) in flights() + [slot()]:
        if _seg_dist(p, Vector((a[0], y0 + 1.0, a[1])), Vector((b[0], y1 + 1.0, b[1]))) < 2.2:
            return 0.12
    # beside the water: the faces the curtains stand 0.5 m in front of
    if abs(p.x) < 9.0 and p.z > -27.0 and p.y < LIP_Y + 2.0:
        return 0.3
    x0, y0, z0, x1, y1, z1 = GROTTO
    if x0 - 2 < p.x < x1 + 2 and y0 - 2 < p.y < y1 + 1 and z0 - 2 < p.z < z1 + 2:
        return 0.12
    x0, y0, z0, x1, y1, z1 = CAVE
    if x0 - 2 < p.x < x1 + 2 and y0 - 2 < p.y < y1 + 1 and z0 - 2 < p.z < z1 + 2:
        return 0.15
    return None


# --- the masonry --------------------------------------------------------------------------------------------------------
def _treads(M, a, b, y0, y1, n):
    yaw, pitch, ln, (ux, uz) = _frame(a, b, y0, y1)
    run, rise = ln / n, (y1 - y0) / n
    for i in range(n):
        sc = run * (i + 0.5)
        top = y0 + rise * (i + 1)
        M.block("hewn", (a[0] + ux * sc, top - 0.35, a[1] + uz * sc), (run + 0.03, 0.7, HALF_W * 2.0 - 0.04), yaw + RND.uniform(-1.5, 1.5),
                bevel=0.05, warp=0.03, shade=RND.uniform(0.74, 0.94))
    M.col_box(((a[0] + b[0]) / 2, (y0 + y1) / 2 + rise * 0.5 - 0.2, (a[1] + b[1]) / 2), (math.hypot(ln, y1 - y0) + 0.4, 0.4, HALF_W * 2.0),
              yaw, pitch=pitch)
    M.keeps.append(((min(a[0], b[0]) - 1.4, y0 - 0.4, min(a[1], b[1]) - 1.4), (max(a[0], b[0]) + 1.4, y1 + 3.0, max(a[1], b[1]) + 1.4)))


def _flags(M, x0, z0, x1, z1, y, depth=0.35):
    z = z0
    while z < z1 - 0.05:
        dz = min(RND.uniform(0.9, 1.4), z1 - z)
        x = x0
        while x < x1 - 0.05:
            dx = min(RND.uniform(0.9, 1.6), x1 - x)
            M.block("hewn", (x + dx / 2, y - depth / 2, z + dz / 2), (dx - 0.03, depth, dz - 0.03), RND.uniform(-1.0, 1.0), bevel=0.05,
                    warp=0.015, shade=RND.uniform(0.76, 0.95))
            x += dx
        z += dz
    M.col_box(((x0 + x1) / 2, y - 0.2, (z0 + z1) / 2), (x1 - x0, 0.4, z1 - z0))


def path(M):
    for (a, b, y0, y1) in flights():
        _treads(M, a, b, y0, y1, N_ST)
    a, b, y0, y1 = slot()
    _treads(M, a, b, y0, y1, 15)
    # where a flight leaves a terrace's top for the next: the walk across the top (collision only: the rock is the floor)
    for k in range(4):
        x = 23.0 if k % 2 == 0 else 11.0
        zt = TER_FRONT[k + 1] if k < 3 else up_face_z(SHELF_Y)
        M.col_box((x, TER_TOP[k] - 0.2, (TER_FRONT[k] + zt) / 2), (3.2, 0.4, abs(zt - TER_FRONT[k])))
    # the shelf from the path's arrival to behind the water, the walk in the grotto, the west terrace, the cave and its passage
    # (each patch stops where a tread's top would lie in its plane: coplanar tops flicker)
    _flags(M, 9.0, -18.8, 11.0, -17.1, SHELF_Y)                       # the last flight's top, over its rib's end
    _flags(M, 6.0, -20.2, 9.0, -18.6, SHELF_Y)                        # across the east terrace's top to the grotto
    _flags(M, -8.0, -22.4, 6.0, -20.2, SHELF_Y)                       # behind the water
    _flags(M, W_TER[0] + 0.6, -21.2, W_TER[2] - 0.2, W_TER[3] - 0.4, W_TER[4])
    _flags(M, CAVE[0] + 0.3, CAVE[2] + 0.3, CAVE[3] - 0.3, CAVE[5] - 0.7, CAVE[1], depth=0.3)
    _flags(M, SLOT_X + 0.9, -32.5, CAVE[0] + 0.3, -30.1, CAVE[1], depth=0.3)
    _flags(M, SLOT_X - 0.85, -32.5, SLOT_X + 0.9, -31.05, CAVE[1], depth=0.3)
    # the cave's sill: a low lip of stone across its mouth, at the face's edge
    M.block("hewn", ((CAVE[0] + CAVE[3]) / 2, CAVE[1] + 0.25, CAVE[5] - 1.0), (CAVE[3] - CAVE[0] - 0.4, 0.5, 0.6), 1.5, bevel=0.1, warp=0.06,
            shade=0.7)
    M.col_box(((CAVE[0] + CAVE[3]) / 2, CAVE[1] + 0.45, CAVE[5] - 1.0), (CAVE[3] - CAVE[0], 0.9, 0.6))


def moss(M):
    """Glowing moss: on the terraces' tops by the water, the shelf's edge either side of the lower fall, the grotto's floor edge."""
    # (only on tops held true: the terraces' and the shelf's; the rougher rock would float or bury them)
    spots = [(10.2, TER_TOP[0], -8.6), (9.9, TER_TOP[1], -12.6), (9.6, TER_TOP[2], -16.0), (5.6, SHELF_Y, -19.85), (-5.4, SHELF_Y, -19.85),
             (-6.6, SHELF_Y, -22.9), (6.9, SHELF_Y, -23.0), (10.0, TER_TOP[0], -8.2)]
    for (x, y, z) in spots:
        for _ in range(3):
            M.block("glow", (x + RND.uniform(-0.7, 0.7), y + 0.02, z + RND.uniform(-0.5, 0.5)), (RND.uniform(0.5, 1.1), 0.08, RND.uniform(0.4, 0.8)),
                    RND.uniform(0, 180), bevel=0.03, warp=0.04, shade=1.0)


def glow_material():
    m = bpy.data.materials.get("glow") or bpy.data.materials.new("glow")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (0.16, 0.62, 0.55, 1.0)
    b.inputs["Emission Color"].default_value = (0.2, 0.95, 0.85, 1.0)
    b.inputs["Emission Strength"].default_value = 1.0
    b.inputs["Roughness"].default_value = 0.7


# the way on from the dry bank east of the pool to the first tread (its foot stands in the pool's bowl, 2 m over the bed): rough steps of
# rock along the terrace's foot, (lo, hi) each
BANK_STONES = [((8.8, -2.4, -8.0), (11.1, BANK_Y, -3.9)), ((11.1, -2.4, -5.6), (13.5, 0.62, -3.9)), ((13.5, -2.2, -5.5), (15.9, 0.42, -3.8)),
               ((15.9, -1.8, -5.6), (18.6, 0.24, -3.7))]


def ways():
    """The rock taken off the treads and out of the passage to the cave, in the exported file (landmark_ways.py)."""
    import landmark_ways
    landmark_ways.falling_mountain(os.path.join(OUT, "falling_mountain.glb"), flights(), slot(), HALF_W, IN, CAVE, SLOT_X, BANK_STONES)


def build():
    R.reset()
    glow_material()
    M = R.Mas(4102)
    path(M)
    moss(M)
    blocks, cuts, keep = rock()
    # the hero rock (hero_rock_lib, 30 Nov, the assets audit ART-1): the same fused blocks and cuts (and the new peak), the skin shaped
    # as the library's cliffs are (bedding ledges with a lip, joints, swells; only sinking beside the walks; held within 0.3 m of true
    # behind the curtains), the high's fine relief baked to the cliff's own atlas over a 22k low (reduce_lib.KEEP); the game draws it
    # with rock_baked.gdshader in the library's mossy granite (RockKit.atlas_material), the stone of the outcrops round it
    skin = HR.hero_mass("Cliff", blocks, voxel=0.6, cuts=cuts, disp=1.0, freq=0.075, seed=41, keep=keep + M.keeps, calm=calm,
                        strata=3.2, strata_amp=0.6, joints=0.45, reskin=0.45)
    low, far = HR.finish_hero(skin, "Cliff", "rock", 22000, 2048, os.path.join(OUT, "falling_mountain_rock"), far_tris=1600, seed=42,
                              calm=calm)
    HR.far_colour(far, base=(0.27, 0.29, 0.31), thread=((0.0, LIP_Y, -24.0), (0.0, 0.0, -12.2)), thread_r=4.0)
    rock_objs = [low, HR.hero_collision(low, "Cliff", 0.15)]
    mas = M.finish("FallingMountain")
    for o in mas:
        if o.name.endswith("__glow"):
            o.name = "moss__glow"
    col = M.col_finish("falling_mountain")
    os.makedirs(OUT, exist_ok=True)
    R.export_clean(rock_objs + mas + [col], os.path.join(OUT, "falling_mountain.glb"), "falling_mountain")
    ways()
    R.export([far], os.path.join(OUT, "falling_mountain_far.glb"), "falling_mountain_far")
    print("FALLING_MOUNTAIN shelf %.1f (front z %.1f), cave floor %.1f %s, flights %s, slot %s" % (
        SHELF_Y, SHELF_Z, CAVE[1], CAVE, [(tuple(round(v, 1) for v in f[0]), tuple(round(v, 1) for v in f[1]), round(f[2], 2), round(f[3], 2))
                                         for f in flights()], slot()))


if "--ways" in args:
    ways()
else:
    build()
