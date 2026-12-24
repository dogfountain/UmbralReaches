"""THE MOONBRIDGE (core/world/realm/landmarks/moonbridge.gd; Luke, 24 Nov; modelled 29 Nov): a natural arch of wind-cut rock on the
downs' south crest, the moon's beam through it onto a ring of standing stones.

  tools/blender/run.sh landmark_moonbridge.py -- [--only arch,ring] [--preview DIR]

  art/models/landmarks/moonbridge.glb       the arch (`Arch__rock`: one fused mass, RockKit-coloured; the game draws it with
                                            RockKit's granite), the stair's treads and landings, the crest walk (`__hewn`), the
                                            lectern block; collision `moonbridge-colonly` (the walks) and `Arch-colonly` (the rock)
  art/models/landmarks/moonbridge_far.glb   the arch's silhouette, ~900 triangles, vertex colour, at the file's root
  art/models/landmarks/moonbridge_ring.glb  nine standing stones on a 6.2 m circle (the 5th carved), the paved disc, the slab

Frame: Blender (x, y, z) = the game's local (x, -z, y); origin on the ground at the arch's middle, no rotation; the span runs along X,
the opening along Z, visitors come from -Z (north). Departures from the spec in moonbridge.gd's header, and why:
  - the WEST LEG is a broad pier (x -21 .. -7.2, z -6 .. 6, a flat top at 29 m under a crag): the spec's 40 steps from (-12, 0, -7) to
    (-8, 29, -1) would rise 0.7 m a step; the stair here is five flights of 20 (0.29 m risers, ~0.6 m treads) climbing ROUND the
    pier on ledges of rock (the visitors' face east, the opening's side north, the far face west, the west face south, the visitors'
    face again to the top), each flight on its own face so none runs under another. A first build cut a switchback into the
    pier's face: the channels and lips broke the 10x-reduced rock into shards (studio shots, 29 Nov)
  - the opening is cut along the beam as well as straight up: the moon's line (moonbridge.gd MOON_DIR) crosses the band from
    y 29 at its north face to y 13 at its south, so a straight opening would hide the beam in rock; a sloped tunnel follows it
  - the crest is humped (30 m at the middle, 29 at its ends: crest_y), the chest's hollow floor 29.39 (moonbridge.gd CHEST)
  - normals by angle (reduce_lib.NORMALS_BY_ANGLE): the reduced rock's projected normals streaked the triplanar granite
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import rift_lib as R
import hero_rock_lib as HR
from rift_lib import bl
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []
PREVIEW = args[args.index("--preview") + 1] if "--preview" in args else ""
OUT = os.path.join(R.MODELS, "landmarks")
RND = random.Random(4301)

# --- the arch -----------------------------------------------------------------------------------------------------------
MOON = Vector((0.0, -0.85, 0.52)).normalized()     # = moonbridge.gd MOON_DIR (game frame)
APERTURE = Vector((0.0, 21.0, 0.0))
CREST_Y = 30.0                                     # the crest walk's top
FOOT = -3.0                                        # the rock's feet, under the ground

# --- the stair (game frame) ---------------------------------------------------------------------------------------------
# A ledge path round the broad west pier, anticlockwise from above: its south face east, the opening's side north, the north
# face west, the west face south, the south face east again to the pier's flat top (29 m), then onto the crest. Each flight's
# treads sit on a ledge of rock (a "rib", part of the rock mass) with a low kerb at its edge: nothing is cut into the pier (a
# switchback of channels cut in it broke the 10x-reduced rock into shards, studio shots 29 Nov).
PX0, PX1, PZ0, PZ1, PTOP = -21.0, -7.2, -6.0, 6.0, 29.0      # the pier's faces and its flat top
IN, OUT_ = 0.3, 1.4                                # a tread reaches this far into the pier, and this far out from its face
LANE = (OUT_ - IN) / 2                             # the walk's centre off the face (0.55)
HALF_W = (OUT_ + IN) / 2                           # half a tread's length across the walk (0.85)
N_FL, N_ST, RISE = 5, 20, 0.29                     # 29 m: the crest's west end (crest_y(-8.6)) and the pier's top
TOP_X = -8.7                                       # where the last flight arrives on the south face


def flights():
    """[((ax, az), (bx, bz), y0, y1)]: each flight's walk centre line, bottom to top."""
    zs, xe, zn, xw = PZ0 - LANE, PX1 + LANE, PZ1 + LANE, PX0 - LANE
    pts = [((PX0 + 1.0, zs), (PX1 - IN, zs)),
           ((xe, PZ0 + IN), (xe, PZ1 - IN)),
           ((PX1 - IN, zn), (PX0 + IN, zn)),
           ((xw, PZ1 - IN), (xw, PZ0 + IN)),
           ((PX0 + IN, zs), (TOP_X, zs))]
    h = N_ST * RISE
    return [(a, b, k * h, (k + 1) * h) for k, (a, b) in enumerate(pts)]


def landings():
    """[(x0, z0, x1, z1, y)]: the corner squares between flights (SE, NE, NW, SW), outside the pier's corner."""
    h = N_ST * RISE
    sq = [(PX1 - IN, PZ0 - OUT_, PX1 + OUT_, PZ0 + IN), (PX1 - IN, PZ1 - IN, PX1 + OUT_, PZ1 + OUT_),
          (PX0 - OUT_, PZ1 - IN, PX0 + IN, PZ1 + OUT_), (PX0 - OUT_, PZ0 - OUT_, PX0 + IN, PZ0 + IN)]
    return [(x0, z0, x1, z1, (k + 1) * h) for k, (x0, z0, x1, z1) in enumerate(sq)]


TOP_LANDING = (-10.6, PZ0 - OUT_, PX1 + 0.4, -1.75, PTOP)     # the pier's top where the last flight arrives, to the crest walk


def _flight_frame(a, b, y0, y1):
    """yaw (deg, rift_lib: from game +x toward -z), pitch (deg), horizontal length, unit direction, outward normal (x, z)."""
    dx, dz = b[0] - a[0], b[1] - a[1]
    ln = math.hypot(dx, dz)
    ux, uz = dx / ln, dz / ln
    nx, nz = uz, -ux                                # right of travel; anticlockwise round the pier from above, that is outward
    return math.degrees(math.atan2(-dz, dx)), math.degrees(math.atan2(y1 - y0, ln)), ln, (ux, uz), (nx, nz)


def crest_y(x):
    """The crest walk's top at x: a gentle hump, 30 at the middle, 29 at its ends (x +-8.6) where the stair arrives."""
    t = min(1.0, abs(x) / 8.6)
    return CREST_Y - 1.0 * t * t


def _band(cx, cy, a, b, p, th):
    """A point on a superellipse (centre (cx, cy), semi-axes a, b, exponent p) at parameter th (0 east .. pi west), and its tangent
    angle (degrees, rising toward +x)."""
    c, s_ = math.cos(th), math.sin(th)
    x = cx + a * math.copysign(abs(c) ** (2.0 / p), c)
    y = cy + b * (abs(s_) ** (2.0 / p))
    return x, y


def _ring_blocks(cx, cy, a, b, p, n, th0, th1, half_r, half_z, out):
    """Blocks laid along a superellipse arc from th0 to th1: each a box whose middle is on the curve, turned to its tangent."""
    for i in range(n):
        ta = th0 + (th1 - th0) * i / n
        tb = th0 + (th1 - th0) * (i + 1) / n
        xa, ya = _band(cx, cy, a, b, p, ta)
        xb, yb = _band(cx, cy, a, b, p, tb)
        ln = math.hypot(xb - xa, yb - ya)
        ang = math.degrees(math.atan2(yb - ya, xb - xa))
        hr = half_r(0.5 * (ta + tb)) if callable(half_r) else half_r
        hz = half_z(0.5 * (ta + tb)) if callable(half_z) else half_z
        # rift_lib: pitch raises the box's local +x end; a block from a to b
        if xb < xa:
            ang = math.degrees(math.atan2(ya - yb, xa - xb))
        out.append(((0.5 * (xa + xb), 0.5 * (ya + yb), 0.0), (ln * 0.5 + 0.9, hr, hz), 0.0, ang, 0.0))


def ledges():
    """The rock under the path: per flight a rib (its top just under the treads, 0.8 m into the pier, 0.35 m past the treads) and a
    kerb along its outer edge 0.5 m over the walk; per corner a shelf. The first flight's rib reaches the ground (a ramp of rock)."""
    out = []
    for (a, b, y0, y1) in flights():
        yaw, pitch, ln, (ux, uz), (nx, nz) = _flight_frame(a, b, y0, y1)
        p = math.radians(pitch)
        run = ln / N_ST
        top0 = y0 + RISE - 0.6                     # the rib's top at the flight's start (s = 0): 0.1 into each tread's front edge
        for (k_in, k_out, over, ht) in ((-IN - 0.5, OUT_ + 0.35, 0.0, 4.0 if y0 == 0.0 else 1.0),      # the rib
                                        (OUT_, OUT_ + 0.35, 0.5 + 0.7 + 0.1, 0.45)):                     # the kerb
            sm = ln / 2
            top = top0 + math.tan(p) * sm + over
            cy = top - ht / math.cos(p)
            off = (k_in + k_out) / 2 - LANE
            cx = (a[0] + b[0]) / 2 + nx * off
            cz = (a[1] + b[1]) / 2 + nz * off
            out.append(((cx, cy, cz), (ln / 2 + (1.0 if over == 0.0 else 0.0) + run * 0.5, ht, (k_out - k_in) / 2), yaw, pitch, 0.0))
    for (x0, z0, x1, z1, y) in landings():
        out.append((((x0 + x1) / 2, y - 1.35, (z0 + z1) / 2), ((x1 - x0) / 2 + 0.35, 1.25, (z1 - z0) / 2 + 0.35), 0.0, 0.0, 0.0))
    return out


def arch_rock():
    """The arch's fused rock: a curved band (the span) on a broad west pier and a slender east leg, cut by a rounded opening, the
    beam's tunnel, the stair's ledges and the crest walk."""
    blocks = [
        # the west pier: broad and flat-topped (29 m), its faces true where the ledge path climbs them
        (((PX0 + PX1) / 2, (FOOT + PTOP) / 2, (PZ0 + PZ1) / 2), ((PX1 - PX0) / 2, (PTOP - FOOT) / 2, (PZ1 - PZ0) / 2), 0.0, 0.0, 0.0),
        # its low shoulders where no flight runs: the north face under 10 m, the west face under 13 m (a batter, not a box's foot)
        ((-16.5, 3.5, PZ1 + 0.9), (4.6, 6.5, 2.4), -6.0, 0.0, 6.0),
        ((-11.0, 1.5, PZ1 + 0.8), (3.2, 4.5, 2.2), 14.0, -5.0, 0.0),
        ((PX0 - 1.2, 4.0, 0.4), (2.4, 7.0, 4.8), 9.0, 0.0, -5.0),
        ((PX0 - 0.6, 1.0, -3.0), (2.0, 4.0, 2.4), -20.0, 6.0, 0.0),
        # the crag on its top, west of where the stair arrives: the pier's summit is rock, not a table
        ((-16.6, 30.8, 1.4), (4.6, 3.2, 3.9), 22.0, -6.0, 4.0),
        ((-13.2, 30.0, 3.4), (3.0, 2.4, 2.4), -15.0, 5.0, 0.0),
        # the east leg, under the band's foot, flaring at the ground
        ((12.0, (FOOT + 14.0) / 2, 0.0), (4.6, (14.0 - FOOT) / 2, 4.6), 5.0, 0.0, 0.0),
        ((12.6, 1.2, 0.4), (5.6, 4.2, 5.4), -8.0, 0.0, 0.0),
        # the detached boulder at the east foot
        ((18.6, 0.9, 5.6), (1.9, 1.7, 1.6), 25.0, 8.0, 0.0),
    ]
    blocks += ledges()
    # the band: a flattened superellipse over the opening, thickest at the springings, 7 m deep at the crown and 9.6 at the feet
    _ring_blocks(0.0, 11.0, 12.0, 16.6, 3.5, 14, 0.0, math.pi, lambda th: 3.0 + 1.6 * abs(math.cos(th)),
                 lambda th: 3.5 + 1.3 * abs(math.cos(th)), blocks)
    beam_roll = math.degrees(math.atan2(-MOON.y, MOON.z))        # the tunnel's length along the beam (rift_lib: roll about x)
    cuts = [
        ((0.0, 5.0, 0.0), (6.8, 8.0, 9.0)),                                   # the opening, straight up to the springing (y 13)
        ((APERTURE.x, APERTURE.y, APERTURE.z), (4.0, 3.6, 13.0), 0.0, 0.0, beam_roll),   # the beam's way through
    ]
    # the opening's rounded head: slabs under each edge of a superellipse from the springings (y 13) to the crown (y 24.6)
    n = 10
    for i in range(n):
        ta, tb = math.pi * i / n, math.pi * (i + 1) / n
        xa, ya = _band(0.0, 13.0, 6.8, 11.6, 2.4, ta)
        xb, yb = _band(0.0, 13.0, 6.8, 11.6, 2.4, tb)
        mx, my = 0.5 * (xa + xb), 0.5 * (ya + yb)
        ln = math.hypot(xb - xa, yb - ya)
        # the slab's top edge on the curve, reaching in to the axis (0, 13): its middle halfway along the inward normal
        nx, ny = -(yb - ya) / ln, (xb - xa) / ln                     # left normal of a -> b (a runs east to west: it points down/in)
        if nx * (0.0 - mx) + ny * (13.0 - my) < 0.0:
            nx, ny = -nx, -ny
        d = abs((0.0 - mx) * nx + (13.0 - my) * ny) + 0.3
        ang = math.degrees(math.atan2(ya - yb, xa - xb))
        cuts.append(((mx + nx * d * 0.5, my + ny * d * 0.5, 0.0), (ln * 0.5 + 0.15, d * 0.5, 9.0), 0.0, ang, 0.0))
    # the crest walk, sunk between low rims, in steps following its hump
    for i in range(9):
        x0 = -8.6 + 17.2 * i / 9
        x1 = -8.6 + 17.2 * (i + 1) / 9
        y = max(crest_y(x0), crest_y(x1))
        cuts.append((((x0 + x1) / 2, y - 0.35 + 1.85, 0.0), ((x1 - x0) / 2 + 0.05, 1.85, 1.9)))
    # over the pier's top where the last flight arrives: the band's shoulder taken down to the flags
    x0, z0, x1, z1, y = TOP_LANDING
    cuts.append((((x0 + x1) / 2, y - 0.35 + 2.2, (z0 + z1) / 2 + 0.1), ((x1 - x0) / 2 + 0.2, 2.2, (z1 - z0) / 2 + 0.15)))
    keep = [((-8.6, CREST_Y - 1.4, -1.9), (8.6, CREST_Y + 3.2, 1.9))]
    for (x0, z0, x1, z1, y) in landings() + [TOP_LANDING]:
        keep.append(((x0, y - 0.4, z0), (x1, y + 3.0, z1)))
    return blocks, cuts, keep


def _seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-6)))
    return (p - (a + ab * t)).length


def calm(g):
    """Where the rock's roughening is held near true: the ledge path (its rib, kerb and the pier face beside it), the crest's rims,
    the beam's way."""
    p = Vector(g)
    for (a, b, y0, y1) in flights():
        if _seg_dist(p, Vector((a[0], y0 + 1.0, a[1])), Vector((b[0], y1 + 1.0, b[1]))) < 2.0:
            return 0.12
    for (x0, z0, x1, z1, y) in landings() + [TOP_LANDING]:
        if x0 - 1.5 < p.x < x1 + 1.5 and z0 - 1.5 < p.z < z1 + 1.5 and y - 2.0 < p.y < y + 3.0:
            return 0.12
    if p.y > CREST_Y - 1.5 and abs(p.x) < 9.2 and abs(p.z) < 3.2:
        return 0.1
    if _seg_dist(p, APERTURE - MOON * 16.0, APERTURE + MOON * 16.0) < 5.5:
        return 0.35
    return None


# --- the masonry --------------------------------------------------------------------------------------------------------
def stair(M):
    for (a, b, y0, y1) in flights():
        yaw, pitch, ln, (ux, uz), (nx, nz) = _flight_frame(a, b, y0, y1)
        run = ln / N_ST
        for i in range(N_ST):
            sc = run * (i + 0.5)
            top = y0 + RISE * (i + 1)
            M.block("hewn", (a[0] + ux * sc, top - 0.35, a[1] + uz * sc), (run + 0.03, 0.7, HALF_W * 2.0 - 0.04), yaw + RND.uniform(-1.5, 1.5),
                    bevel=0.05, warp=0.03, shade=RND.uniform(0.78, 0.98))
        # collision: one ramp through the tread middles (no lip for the capsule), from the landing below to the one above
        M.col_box(((a[0] + b[0]) / 2, (y0 + y1) / 2 + RISE * 0.5 - 0.2, (a[1] + b[1]) / 2), (math.hypot(ln, y1 - y0) + 0.4, 0.4, HALF_W * 2.0),
                  yaw, pitch=pitch)
        M.keeps.append(((min(a[0], b[0]) - 0.5 - abs(nx), y0 - 0.4, min(a[1], b[1]) - 0.5 - abs(nz)),
                        (max(a[0], b[0]) + 0.5 + abs(nx), y1 + 3.0, max(a[1], b[1]) + 0.5 + abs(nz))))
    for (x0, z0, x1, z1, y) in landings() + [TOP_LANDING]:
        _flags(M, x0, z0, x1, z1, y)
    # the ground at the stair's foot: a few set stones
    (a, b, y0, y1) = flights()[0]
    _flags(M, a[0] - 2.4, a[1] - HALF_W - 0.3, a[0] + 0.1, a[1] + HALF_W, 0.12)


def _flags(M, x0, z0, x1, z1, y, depth=0.35, gap=None):
    """Flagstones over a rectangle, top at y (`gap`: a rectangle left out); the collision slab under them."""
    z = z0
    while z < z1 - 0.05:
        dz = min(RND.uniform(0.9, 1.4), z1 - z)
        x = x0
        while x < x1 - 0.05:
            dx = min(RND.uniform(0.9, 1.6), x1 - x)
            cx, cz = x + dx / 2, z + dz / 2
            if gap is None or not (gap[0] < cx < gap[2] and gap[1] < cz < gap[3]):
                M.block("hewn", (cx, y - depth / 2, cz), (dx - 0.03, depth, dz - 0.03), RND.uniform(-1.0, 1.0), bevel=0.05, warp=0.015,
                        shade=RND.uniform(0.8, 1.0))
            x += dx
        z += dz
    M.col_box(((x0 + x1) / 2, y - 0.2, (z0 + z1) / 2), (x1 - x0, 0.4, z1 - z0))


def crest(M):
    """The crest walk's flags, following its hump (crest_y), the chest's hollow, the lectern block at the top."""
    hollow = (4.5, -0.4, 6.5, 1.6)                        # x0 z0 x1 z1: the chest's hollow (moonbridge.gd CHEST (5.5, 29.8, 0.6))
    xs = [-8.6 + 17.2 * i / 9 for i in range(10)]
    for x0, x1 in zip(xs, xs[1:]):
        y = max(crest_y(x0), crest_y(x1))
        _flags(M, x0, -1.75, x1, 1.75, y, gap=hollow)
    yh = crest_y(5.5) - 0.2
    _flags(M, hollow[0], hollow[1], hollow[2], hollow[3], yh, depth=0.25)
    # the highest point: a flat block of rock, 2 x 2 m, the tablet stands on it (moonbridge.gd CREST_TOP (0, 31.2, 0))
    M.block("hewn", (0.0, CREST_Y + 0.6 - 0.75, 0.0), (2.0, 1.5, 2.0), 7.0, bevel=0.12, warp=0.06, shade=0.86)
    M.col_box((0.0, CREST_Y + 0.6 - 0.5, 0.0), (2.0, 1.0, 2.0), 7.0)
    M.keeps.append(((-8.6, crest_y(8.6) - 0.4, -1.75), (8.6, CREST_Y + 3.0, 1.75)))


def ways():
    """The top landing's solid ends where the last flight arrives (landmark_ways.py)."""
    import landmark_ways
    landmark_ways.moonbridge(os.path.join(OUT, "moonbridge.glb"), TOP_X, TOP_LANDING, PZ0 - LANE + HALF_W)


def asset_arch():
    R.reset()
    M = R.Mas(4302)
    stair(M)
    crest(M)
    blocks, cuts, keep = arch_rock()
    # the hero rock (hero_rock_lib, 30 Nov, the assets audit ART-1): the same fused blocks and cuts, the skin shaped as the library's
    # cliffs are (swells, bedding ledges with a lip, vertical joints; only sinking beside the walks and the beam's way), the high's
    # fine relief baked to the arch's own atlas over an 18k low (kept from the 10x cut: reduce_lib.KEEP); the game draws it with
    # rock_baked.gdshader in the library's granite (RockKit.atlas_material), the stone of the slabs round its feet
    skin = HR.hero_mass("Arch", blocks, voxel=0.32, cuts=cuts, disp=0.4, freq=0.1,         # (1 Dec, the model audit: 0.95 folded the skin: magenta)
                         seed=43, keep=keep + M.keeps, calm=calm,
                        strata=2.2, strata_amp=0.4, joints=0.35)
    low, far = HR.finish_hero(skin, "Arch", "rock", 18000, 2048, os.path.join(OUT, "moonbridge_rock"), far_tris=1400, seed=44, calm=calm)
    HR.far_colour(far, base=(0.29, 0.29, 0.33))
    rock = [low, HR.hero_collision(low, "Arch", 0.18)]
    mas = M.finish("Moonbridge")
    col = M.col_finish("moonbridge")
    os.makedirs(OUT, exist_ok=True)
    R.export_clean(rock + mas + [col], os.path.join(OUT, "moonbridge.glb"), "moonbridge")
    ways()
    R.export([far], os.path.join(OUT, "moonbridge_far.glb"), "moonbridge_far")
    # where things stand, for the game's constants
    print("MOONBRIDGE crest y %.2f (ends %.2f), top block %.2f, hollow floor %.2f, flights %s" % (CREST_Y, crest_y(8.6), CREST_Y + 0.6, crest_y(5.5) - 0.2,
          [(tuple(round(v, 1) for v in f[0]), tuple(round(v, 1) for v in f[1]), round(f[2], 1), round(f[3], 1)) for f in flights()]))
    if PREVIEW:
        vis = [o for o in rock + mas if not o.name.endswith("-colonly")]
        views = [((0, 12, -60), (0, 16, 0), 30), ((-45, 20, -40), (-8, 14, 0), 30), ((40, 10, 40), (0, 14, 0), 30),
                 ((-14, 34, -16), (-8, 20, -4), 26), ((0, 5, -14), (0, 26, 6), 20)]
        R.review(vis, os.path.join(PREVIEW, "moonbridge"), [(tuple(bl(p)), tuple(bl(t)), lens) for p, t, lens in views])


# --- the ring ------------------------------------------------------------------------------------------------------------
RING_R = 6.2


def asset_ring():
    R.reset()
    M = R.Mas(4303)
    # the paved disc, 7 m radius, its top at 0.15: flagstones in rings
    for ring_i, (r0, r1) in enumerate([(0.0, 2.0), (2.0, 4.4), (4.4, 7.0)]):
        n = 1 if r0 == 0.0 else int(math.tau * (r0 + r1) * 0.5 / 1.3)
        for i in range(n):
            if n == 1:
                M.block("hewn", (0.0, 0.15 - 0.17, 0.0), (3.6, 0.34, 3.6), 45.0, bevel=0.06, shade=0.86)
                continue
            a0 = math.tau * i / n + ring_i * 0.21
            a1 = math.tau * (i + 1) / n + ring_i * 0.21
            am = (a0 + a1) / 2
            rm = (r0 + r1) / 2
            ln = (a1 - a0) * rm - 0.06
            M.block("hewn", (math.cos(am) * rm, 0.15 - 0.17, math.sin(am) * rm), (ln, 0.34, r1 - r0 - 0.06), -math.degrees(am) + 90.0,
                    bevel=0.05, warp=0.02, shade=RND.uniform(0.78, 0.97))
    M.col_box((0.0, -0.05, 0.0), (14.0, 0.4, 14.0))
    # the slab at the centre: 1.6 x 1 m, 0.5 m high
    M.block("stone", (0.0, 0.15 + 0.25, 0.0), (1.6, 0.5, 1.0), 12.0, bevel=0.07, shade=0.82)
    M.col_box((0.0, 0.15 + 0.25, 0.0), (1.6, 0.5, 1.0), 12.0)
    # nine stones on the circle, 3.2 - 4.6 m, leaning a little; the 5th carved on its face to the centre
    for i in range(9):
        a = math.tau * i / 9.0 + 0.17
        x, z = math.cos(a) * RING_R, math.sin(a) * RING_R
        h = RND.uniform(3.2, 4.6)
        w = RND.uniform(1.0, 1.4)
        t = RND.uniform(0.55, 0.75)
        face = -math.degrees(a) + 90.0                     # its broad face to the centre
        lean = RND.uniform(-6.0, 6.0)
        M.block("stone", (x, 0.15 + h / 2 - 0.6, z), (w, h + 0.6, t), face, roll=lean, bevel=0.14, warp=0.08, shade=RND.uniform(0.72, 0.9))
        M.col_box((x, 0.15 + h / 2 - 0.6, z), (w, h + 0.6, t), face)
        if i == 4:                                         # the carved one: grooves cut into its inner face (dark set)
            inward = Vector((-math.cos(a), 0.0, -math.sin(a)))
            for j in range(5):
                gy = 0.15 + 1.0 + j * 0.42
                c = Vector((x, gy, z)) + inward * (t / 2 + 0.005)
                M.block("dark", (c.x, c.y, c.z), (w * RND.uniform(0.35, 0.7), 0.06, 0.03), face, bevel=0.0, warp=0.0, shade=0.2)
    mas = M.finish("MoonbridgeRing")
    col = M.col_finish("moonbridge_ring")
    os.makedirs(OUT, exist_ok=True)
    R.export_clean(mas + [col], os.path.join(OUT, "moonbridge_ring.glb"), "moonbridge_ring")
    if PREVIEW:
        R.review(mas, os.path.join(PREVIEW, "moonbridge_ring"), [(tuple(bl((14, 6, -12))), tuple(bl((0, 1.5, 0))), 30)])


if "--ways" in args:
    ways()
elif not ONLY or "arch" in ONLY:
    asset_arch()
if "--ways" not in args and (not ONLY or "ring" in ONLY):
    asset_ring()
