"""THE DROWNED TOWER (core/world/realm/landmarks/drowned_tower.gd; Luke, 24 Nov; modelled 29 Nov): a leaning stone tower on a
rock island in Stillwater's lake, its top room lit by one window.

  tools/blender/run.sh landmark_drowned_tower.py -- [--only tower,causeway] [--preview DIR]

  art/models/landmarks/drowned_tower.glb      the island's rock crown, the tower (dressed masonry, leaning 4 degrees east), the
                                              spiral stair inside it, the lit room, the slate roof with its hole, the window
                                              glass `window__glow`; collision `-colonly`
  art/models/landmarks/drowned_tower_far.glb  the silhouette, ~200 triangles, vertex colour, at the file's root
  art/models/landmarks/drowned_causeway.glb   the stepping stones from the island's south shore to the lake's, the mooring post
                                              and the half-sunk punt; each stone's top walkable

Frame: Blender (x, y, z) = the game's local (x, -z, y). The tower's origin is the island's middle at its flat top (world y 2.4;
the lake at local -3.3). The game's local +Z (south, the causeway, the door) is Blender -Y. The tower is built upright and then
leant 4 degrees toward +X about the origin; the room's points are printed after the lean (TOWER_POINTS) for drowned_tower.gd.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector, Matrix
from reach_west_lib import *     # noqa: F401,F403
import reach_west_lib as L
import bpy
import bmesh

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []
OUT = os.path.join(MODELS, "landmarks")

LEAN = math.radians(4.0)
TOP = 0.12                      # the island's flat top over the origin (the land is lifted to the origin: no z-fight)
LAKE = -3.3                     # the water line, local
H = 26.0                        # the parapet
R_IN = 2.6                      # the shaft
NEWEL = 0.55
TREAD_OUT = 2.5
FLOOR = 20.8                    # the lit room's floor
STEPS = 200                     # up to HATCH_Z...
HATCH_Z, HATCH_N = 18.5, 10     # ...and the last ones, steeper, wholly inside the hatch: under the floor he keeps 2 m of head room
HATCH_DTH = math.radians(10.5)
DOOR_TH = -math.pi * 0.5        # the door faces the game's +Z (Blender -Y)
WIN_TH = -math.pi * 0.25        # the window faces the game's (0.707, 0, 0.707)
WIN_Z = 21.6
LANDINGS = (5.2, 10.4, 15.6)
LAND_DTH = math.radians(55.0)
# the turn per step: the stair starts 25 degrees past the door and must end with its last turn on the room's west side (the
# hatch there, away from the table, the chair and the window): 197 steps, the three landings and the hatch's ten land the top at 200 degrees
STEP_DTH = math.radians((200.0 + 7 * 360.0 + 65.0 - 165.0 - 105.0) / 197.0)


def G(x, y, z):
    """The game's local (x, y, z) -> Blender."""
    return Vector((x, -z, y))


def ang_d(a, b):
    return abs(((a - b + math.pi) % math.tau) - math.pi)


def wedge(P, key, r0, r1, th0, th1, z0, z1, seg=3):
    """A ring sector from radius r0 to r1, angle th0 to th1, z0 to z1: a closed prism."""
    bm = P.of(key)
    ths = [th0 + (th1 - th0) * i / seg for i in range(seg + 1)]
    bot_i = [bm.verts.new((math.cos(t) * r0, math.sin(t) * r0, z0)) for t in ths]
    bot_o = [bm.verts.new((math.cos(t) * r1, math.sin(t) * r1, z0)) for t in ths]
    top_i = [bm.verts.new((math.cos(t) * r0, math.sin(t) * r0, z1)) for t in ths]
    top_o = [bm.verts.new((math.cos(t) * r1, math.sin(t) * r1, z1)) for t in ths]
    for i in range(seg):
        bm.faces.new((top_i[i], top_o[i], top_o[i + 1], top_i[i + 1]))
        bm.faces.new((bot_i[i + 1], bot_o[i + 1], bot_o[i], bot_i[i]))
        bm.faces.new((bot_o[i], bot_o[i + 1], top_o[i + 1], top_o[i]))
        bm.faces.new((bot_i[i + 1], bot_i[i], top_i[i], top_i[i + 1]))
    bm.faces.new((bot_i[0], bot_o[0], top_o[0], top_i[0]))
    bm.faces.new((top_i[seg], top_o[seg], bot_o[seg], bot_i[seg]))


# ============================================================================================
# THE ISLAND
# ============================================================================================
def isle_r(th, k):
    """The crown's radius at angle th on ring k (0 the top's edge, out to the plunge)."""
    n = L.fbm(Vector((math.cos(th) * 2.0, math.sin(th) * 2.0, k * 0.7)), 3)
    return n


SHORE_R = 13.5                  # where the rock meets the water on the south (drowned_tower.gd's causeway starts here)


def stair_down():
    """The steps down the island's south face: (radius out from the middle, the step's top), from the flat top to the water."""
    out = []
    n = 13
    for i in range(n):
        f = (i + 1) / n
        r = 7.1 + (SHORE_R - 0.4 - 7.1) * f
        z = TOP + (LAKE + 0.25 - TOP) * f
        out.append((r, z))
    return out


def build_isle(P, Pc, rnd):
    # The land is already an island mound (landmark_sites.gd lifts it to the origin within 7 m and down to the bed by 17 m). The
    # rock crown lies over it a hand proud and plunges under the water past the mound's waterline, so nothing of the smooth
    # mound shows and no edge of rock stands in the air: its outer ring is a metre under the lake bed's slope.
    prof = [(0.0, TOP), (6.6, TOP), (7.6, TOP - 0.25), (9.0, -0.35), (10.4, -0.95), (11.6, -1.9), (12.6, -2.9),
            (13.4, -3.8), (14.2, -5.2), (14.6, -7.0)]
    n = 56
    rings = []
    for k, (r, z) in enumerate(prof):
        ring = []
        for i in range(n):
            th = math.tau * i / n
            if r == 0.0:
                ring.append(Vector((0.0, 0.0, z)))
                continue
            amp = 0.0 if k <= 1 else (0.35 + 0.18 * k)
            rr = r + amp * isle_r(th, k) * 1.6
            zz = z + (0.0 if k <= 1 else 0.3 * L.fbm(Vector((math.cos(th) * 3.1, math.sin(th) * 3.1, k)), 2))
            ring.append(Vector((math.cos(th) * rr, math.sin(th) * rr, zz)))
        rings.append(ring)
    bm = P.of("stone")
    vr = [[bm.verts.new(p) for p in ring] for ring in rings]
    for k in range(len(vr) - 1):
        for i in range(n):
            a, b = vr[k][i], vr[k][(i + 1) % n]
            c, d = vr[k + 1][(i + 1) % n], vr[k + 1][i]
            if k == 0:
                bm.faces.new((a, c, d)) if a is not b else None
            else:
                bm.faces.new((a, b, c, d))
    bm.faces.new([vr[-1][i] for i in range(n)][::-1])    # the bottom, deep under the bed: a closed solid
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    # boulders on the shore at the waterline and a few on the top's edge
    for i in range(26):
        th = rnd.uniform(0.0, math.tau)
        if ang_d(th, DOOR_TH) < 0.35:
            continue                        # the causeway lands here
        r = rnd.uniform(10.6, 13.0)
        z = LAKE + rnd.uniform(-0.4, 0.5)
        L.rock_lump(P, "stone", (math.cos(th) * r, math.sin(th) * r, z), (rnd.uniform(0.8, 1.9), rnd.uniform(0.7, 1.5), rnd.uniform(0.6, 1.2)), rnd)
    for i in range(9):
        th = rnd.uniform(0.0, math.tau)
        if ang_d(th, DOOR_TH) < 0.5:
            continue
        r = rnd.uniform(6.8, 8.2)
        L.rock_lump(P, "stone", (math.cos(th) * r, math.sin(th) * r, TOP - 0.1), (rnd.uniform(0.6, 1.2), rnd.uniform(0.5, 1.0), rnd.uniform(0.3, 0.6)), rnd)
    # a worn path of flags across the flat top from the door, then rough steps cut down the rock to the water, where the
    # causeway's first stone lies (SHORE_R): each flag and step a block sunk into the rock, never laid on its surface
    for j in range(3):
        y = -4.6 - j * 0.85
        L.dbox(P, "ashlar", (rnd.uniform(-0.15, 0.15), y, TOP - 0.1), (1.1 + rnd.uniform(-0.1, 0.2), 0.72, 0.4), yaw=rnd.uniform(-0.12, 0.12), bevel=0.05, warp=0.02)
    for (r, z) in stair_down():
        L.dbox(P, "ashlar", (rnd.uniform(-0.08, 0.08), -r, z - 0.6), (1.5 + rnd.uniform(0.0, 0.3), 0.62, 1.2), yaw=rnd.uniform(-0.06, 0.06), bevel=0.06, warp=0.03)
        box(Pc, "stone", (0.0, -r, z - 0.6), (1.6, 0.62, 1.2))
    # the door leaf, floating 2 m out on the water (the tale: it floats in the lake)
    box(P, "timber", (3.6, -15.8, LAKE + 0.03), (1.5, 2.3, 0.1), yaw=0.5, pitch=0.03)


# ============================================================================================
# THE TOWER (upright; leant at the end)
# ============================================================================================
def stair_plan():
    """The treads: [(th0, th1, z_top, kind)], kind 'step' or 'landing'; the stair rises anticlockwise from inside the door."""
    out = []
    rise = (HATCH_Z - 0.2) / STEPS
    th = DOOR_TH + math.radians(25.0)
    z = 0.2
    pending = list(LANDINGS)
    for i in range(STEPS):
        z += rise
        if pending and z >= pending[0]:
            out.append((th, th + LAND_DTH, pending[0], "landing"))
            th += LAND_DTH
            z = pending.pop(0)
            continue
        out.append((th, th + STEP_DTH * 1.12, z, "step"))
        th += STEP_DTH
    assert FLOOR - 0.3 - z >= 1.9, "head room under the lit room's floor"
    rise = (FLOOR - z) / HATCH_N
    for i in range(HATCH_N):
        z += rise
        out.append((th, th + HATCH_DTH * 1.12, z, "step"))
        th += HATCH_DTH
    return out, th


def wall_solid_fn(top_fn, slits, z0):
    """The tower wall's mask at (th, v) of a ring segment that starts at z0."""
    def solid(th, v):
        z = z0 + v
        if z > top_fn(th):
            return False
        # the door: 1.6 x 2.4, a round head
        du = ang_d(th, DOOR_TH) * 3.4
        if du < 0.8 and z < 2.6 + 0.8 * math.sqrt(max(0.0, 1.0 - (du / 0.8) ** 2)) and z > TOP - 0.2:
            return False
        # the one window: 1.1 x 1.8, a pointed head
        dw = ang_d(th, WIN_TH) * 3.05
        if dw < 0.55 and WIN_Z - 0.9 < z < WIN_Z + 0.9 + 0.45 * (1.0 - dw / 0.55):
            return False
        # the balcony's door on the east at 14
        if ang_d(th, 0.0) * 3.27 < 0.48 and 14.05 < z < 16.2:
            return False
        # the stair's slits
        for (sth, sz) in slits:
            if ang_d(th, sth) * 3.3 < 0.09 and sz - 0.5 < z < sz + 0.5:
                return False
        # the breach on the lake side (north, Blender +Y): courses fallen out of the shaft's wall
        if ang_d(th, math.radians(100.0)) < 0.22 and 16.4 < z < 18.6 - 0.8 * ang_d(th, math.radians(100.0)) / 0.22:
            return False
        return True
    return solid


def build_tower(P, Pc, rnd, plan):
    # the parapet's ragged top: courses collapsed on the lake side (north, +Y), a little everywhere
    def top_fn(th):
        n = L.fbm(Vector((math.cos(th) * 2.3, math.sin(th) * 2.3, 4.0)), 3)
        north = max(0.0, 1.0 - ang_d(th, math.pi * 0.5) / 0.9)
        return H - 0.5 - 0.5 * n - 2.6 * north * north
    slits = []
    for (t0, t1, z, kind) in plan[::14]:
        if 3.0 < z < 19.5 and kind == "step":
            slits.append(((t0 + t1) * 0.5, z + 1.2))
    segs = [(-1.6, 6.0, 4.2), (6.0, 13.0, 3.95), (13.0, 20.0, 3.7), (20.0, H + 0.6, 3.45)]
    for (z0, z1, rout) in segs:
        r = (rout + R_IN) * 0.5
        t = rout - R_IN
        L.ring_wall(P, Pc, "ashlar", (0.0, 0.0), r, z0, z1 - z0, t, wall_solid_fn(top_fn, slits, z0), rnd, ch=0.5, blk=(0.8, 1.4))
    # string courses where the wall steps in (they hide the step and throw a line of moonlight)
    for (zc, rout) in ((6.0, 4.2), (13.0, 3.95), (20.0, 3.7)):
        L.ring_wall(P, Pc, "ashlar", (0.0, 0.0), rout - 0.18, zc - 0.12, 0.3, 0.46,
                    lambda th, v: ang_d(th, DOOR_TH) > 0.3 and ang_d(th, 0.0) > 0.2, rnd, ch=0.3, col=False)
    # a plinth of big blocks round the foot, its bottom a metre into the rock (planted, never on the surface)
    nb = 22
    for i in range(nb):
        th = math.tau * (i + 0.5) / nb
        if ang_d(th, DOOR_TH) < 0.3:
            continue
        L.dbox(P, "ashlar", (math.cos(th) * 4.45, math.sin(th) * 4.45, TOP - 0.35), (1.3, 0.8, 1.2), yaw=th + math.pi * 0.5, bevel=0.06, warp=0.03)
    # the door's threshold and lintel
    L.dbox(P, "ashlar", (0.0, -3.4, TOP + 0.05), (1.9, 1.9, 0.3), bevel=0.05)
    # the newel and the treads
    cyl(P, "ashlar", (0.0, 0.0, -0.5), (0.0, 0.0, FLOOR - 0.1), NEWEL, seg=16)
    cyl(Pc, "stone", (0.0, 0.0, -0.5), (0.0, 0.0, FLOOR - 0.1), NEWEL, seg=8)
    for (t0, t1, z, kind) in plan:
        wedge(P, "ashlar", NEWEL - 0.02, TREAD_OUT, t0, t1, z - 0.28, z, seg=3 if kind == "landing" else 2)
        wedge(Pc, "stone", NEWEL, TREAD_OUT + 0.05, t0, t1, z - 0.3, z, seg=2)
    # the shaft's floor inside the door
    wedge(P, "ashlar", NEWEL, R_IN + 0.05, 0.0, math.tau, TOP - 0.3, TOP + 0.05, seg=24)
    wedge(Pc, "stone", 0.0, R_IN + 0.05, 0.0, math.tau, TOP - 0.3, TOP + 0.05, seg=12)
    # the lit room's floor: boards on joists, open over the stair's last turn (the hatch)
    end_th = plan[-1][1]
    hatch0 = end_th - math.radians(120.0)
    hatch1 = end_th + math.radians(8.0)
    n = 24
    for i in range(n):
        a0 = math.tau * i / n
        a1 = a0 + math.tau / n
        mid = (a0 + a1) * 0.5
        if ang_d(mid, (hatch0 + hatch1) * 0.5) < (hatch1 - hatch0) * 0.5:
            continue
        wedge(P, "timber", 0.0, R_IN + 0.1, a0, a1, FLOOR - 0.12, FLOOR, seg=1)
        wedge(Pc, "stone", 0.0, R_IN + 0.1, a0, a1, FLOOR - 0.3, FLOOR, seg=1)
    for k in range(10):                             # the joists, none across the hatch (he climbs up through it)
        a = math.radians(-20.0 + k * 40.0 if k < 5 else 160.0 + (k - 5) * 40.0)
        if ang_d(a, (hatch0 + hatch1) * 0.5) < (hatch1 - hatch0) * 0.5 + math.radians(6.0):
            continue
        beam(P, "timber", (0.0, 0.0, FLOOR - 0.3), (math.cos(a) * 2.6, math.sin(a) * 2.6, FLOOR - 0.3), 0.22, 0.26)
    # the room: a table and a chair turned to the window, a cold hearth, the lamp's bracket, the chest's alcove step
    tx, ty = 1.2, 1.0                       # the game's (1.2, -1.0) -> Blender (1.2, 1.0)
    box(P, "timber", (tx, ty, FLOOR + 0.76), (1.3, 0.75, 0.06))
    for sx in (-0.55, 0.55):
        for sy in (-0.3, 0.3):
            box(P, "timber", (tx + sx, ty + sy, FLOOR + 0.37), (0.07, 0.07, 0.74))
    wa = WIN_TH
    cx, cy = tx + math.cos(wa) * 0.9, ty + math.sin(wa) * 0.9
    box(P, "timber", (cx, cy, FLOOR + 0.45), (0.45, 0.45, 0.05), yaw=wa)
    for sx in (-0.18, 0.18):
        for sy in (-0.18, 0.18):
            box(P, "timber", (cx + sx, cy + sy, FLOOR + 0.22), (0.05, 0.05, 0.45), yaw=wa)
    box(P, "timber", (cx - math.cos(wa) * 0.2, cy - math.sin(wa) * 0.2, FLOOR + 0.75), (0.05, 0.45, 0.6), yaw=wa)
    hth = math.radians(262.0)
    for k in range(7):
        a = hth + (k - 3) * 0.16
        L.dbox(P, "ashlar", (math.cos(a) * 2.25, math.sin(a) * 2.25, FLOOR + 0.12), (0.4, 0.3, 0.22), yaw=a, bevel=0.04)
    box(P, "dark", (math.cos(hth) * 1.95, math.sin(hth) * 1.95, FLOOR + 0.03), (0.7, 0.7, 0.04), yaw=hth)
    cyl(P, "iron", (0.0, 0.0, 25.6), (0.0, 0.0, 22.75), 0.025, seg=6)
    cyl(P, "iron", (0.0, 0.0, 22.75), (0.0, 0.0, 22.6), 0.22, 0.12, seg=10)
    # the ceiling joists and boards under the roof
    for k in range(6):
        a = math.radians(k * 30.0)
        beam(P, "timber", (math.cos(a) * -2.7, math.sin(a) * -2.7, 25.7), (math.cos(a) * 2.7, math.sin(a) * 2.7, 25.7), 0.2, 0.24)
    # the window's sill, its iron bars and the glass that glows
    wx, wy = math.cos(WIN_TH) * 3.05, math.sin(WIN_TH) * 3.05
    L.dbox(P, "ashlar", (wx * 1.04, wy * 1.04, WIN_Z - 0.97), (1.4, 1.1, 0.16), yaw=WIN_TH + math.pi * 0.5, bevel=0.04)
    for k in (-1, 0, 1):
        off = Vector((-math.sin(WIN_TH), math.cos(WIN_TH), 0.0)) * (k * 0.32)
        cyl(P, "iron", (wx * 1.02 + off.x, wy * 1.02 + off.y, WIN_Z - 0.9), (wx * 1.02 + off.x, wy * 1.02 + off.y, WIN_Z + 0.95), 0.02, seg=5)
    g = P.of("glow")
    tdir = Vector((-math.sin(WIN_TH), math.cos(WIN_TH), 0.0))
    nrm = Vector((math.cos(WIN_TH), math.sin(WIN_TH), 0.0))
    ctr = Vector((math.cos(WIN_TH) * 2.85, math.sin(WIN_TH) * 2.85, WIN_Z))
    pts = [ctr + tdir * -0.55 + Vector((0, 0, -0.9)), ctr + tdir * 0.55 + Vector((0, 0, -0.9)), ctr + tdir * 0.55 + Vector((0, 0, 0.9)),
           ctr + Vector((0, 0, 1.35)), ctr + tdir * -0.55 + Vector((0, 0, 0.9))]
    vf = [g.verts.new(p) for p in pts]
    vb = [g.verts.new(p - nrm * 0.03) for p in pts]
    g.faces.new(vf)
    g.faces.new(vb[::-1])
    for i in range(5):
        j = (i + 1) % 5
        g.faces.new((vf[j], vf[i], vb[i], vb[j]))
    # the broken balcony on the east at 14: corbels, half its slab, a bent iron rail
    for k in (-1, 0, 1):
        a = k * 0.2
        L.dbox(P, "ashlar", (math.cos(a) * 4.15, math.sin(a) * 4.15, 13.7), (0.9, 0.35, 0.45), yaw=a, pitch=0.0, bevel=0.04)
    L.dbox(P, "ashlar", (4.3, -0.45, 14.0), (1.4, 1.2, 0.18), yaw=0.08, roll=-0.06, bevel=0.04)
    box(Pc, "stone", (4.3, -0.45, 13.9), (1.4, 1.2, 0.3))
    cyl(P, "iron", (4.95, -1.0, 14.05), (5.0, -1.0, 15.0), 0.025, seg=5)
    cyl(P, "iron", (5.0, -1.0, 15.0), (5.25, 0.6, 14.55), 0.022, seg=5)
    # the roof: rafters to the apex and courses of slate, some fallen through on the west
    apex = 31.2
    for k in range(12):
        a = math.tau * k / 12
        if ang_d(a, math.pi) < 0.2:
            continue                                    # a broken rafter at the hole
        beam(P, "timber", (math.cos(a) * 3.55, math.sin(a) * 3.55, H - 0.4), (math.cos(a) * 0.15, math.sin(a) * 0.15, apex - 0.15), 0.18, 0.2)
    beam(P, "timber", (-3.4, 0.2, H - 0.3), (-2.0, 0.1, 27.4), 0.18, 0.2)
    slope = math.atan2(apex - (H - 0.4), 3.75)
    sl = math.hypot(apex - (H - 0.4), 3.75)
    nc = 13
    for j in range(nc):
        f = (j + 0.5) / nc
        r = 3.75 * (1.0 - f) + 0.12
        z = (H - 0.35) + (apex - (H - 0.35)) * f
        cnt = max(6, int(math.tau * r / 0.62))
        off = rnd.random()
        for i in range(cnt):
            a = math.tau * (i + off) / cnt
            if ang_d(a, math.pi) < 0.42 and 0.25 < f < 0.7 and rnd.random() < 0.85:
                continue                                # the hole in the roof's west side
            box(P, "slate", (math.cos(a) * (r + 0.08), math.sin(a) * (r + 0.08), z + 0.05),
                (sl / nc * 1.35, math.tau * r / cnt * 1.12, 0.055), yaw=a, roll=0.0, pitch=0.0)
    # (the slates are laid flat then tipped to the slope below, in the roof pass)
    return slope


def tip_slates(objs, slope):
    """Tip each slate to the roof's slope about its own centre: done on the finished slate mesh, island by island."""
    for o in objs:
        if not o.name.endswith("__slate"):
            continue
        bm = bmesh.new()
        bm.from_mesh(o.data)
        for isl in _islands(bm):
            c = sum((v.co for v in isl), Vector()) / len(isl)
            a = math.atan2(c.y, c.x)
            axis = Vector((-math.sin(a), math.cos(a), 0.0))
            R = Matrix.Rotation(slope, 3, axis)
            for v in isl:
                v.co = c + R @ (v.co - c)
        bm.to_mesh(o.data)
        bm.free()


def _islands(bm):
    seen = set()
    out = []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack = [v]
        isl = []
        seen.add(v.index)
        while stack:
            w = stack.pop()
            isl.append(w)
            for e in w.link_edges:
                o = e.other_vert(w)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        out.append(isl)
    return out


def lean(objs):
    R = Matrix.Rotation(LEAN, 4, 'Y')
    for o in objs:
        o.data.transform(R)
        o.data.update()


def leant(p):
    """A point of the upright tower, in Blender, after the lean."""
    return Matrix.Rotation(LEAN, 3, 'Y') @ Vector(p)


def to_game(b):
    return Vector((b.x, b.z, -b.y))


def col_collision(Pc, name):
    objs = finish(Pc, name + "Col")
    col = make_collision(objs, name, 1.0)
    for o in objs:
        bpy.data.objects.remove(o)
    return col


def glow_material():
    m = bpy.data.materials.get("glow") or bpy.data.materials.new("glow")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (0.9, 0.5, 0.16, 1.0)
    b.inputs["Emission Color"].default_value = (1.0, 0.58, 0.2, 1.0)
    b.inputs["Emission Strength"].default_value = 1.1
    b.inputs["Roughness"].default_value = 0.5


def build_far(slope):
    Pf = Parts()
    for (z0, z1, r0, r1) in ((-1.0, 13.0, 4.25, 3.95), (13.0, H, 3.95, 3.5)):
        cyl(Pf, "stone", (0, 0, z0), (0, 0, z1), r0, r1, seg=9)
    cyl(Pf, "slate", (0, 0, H - 0.4), (0, 0, 31.2), 3.8, 0.05, seg=9)
    tower = finish(Pf, "DrownedTowerFar")
    lean(tower)
    Pi = Parts()
    cyl(Pi, "stone", (0, 0, -7.0), (0, 0, TOP), 14.4, 7.0, seg=11)
    isle = finish(Pi, "DrownedIsleFar")
    objs = tower + isle
    for o in objs:
        o.name = o.name.replace("__", "_") + "__far"
    return objs


# ============================================================================================
def asset_tower():
    reset()
    os.makedirs(OUT, exist_ok=True)
    rnd = L.rnd_for(4201)
    glow_material()
    # the island (not leant)
    Pi = Parts()
    Pci = Parts()
    build_isle(Pi, Pci, rnd)
    isle = finish(Pi, "DrownedIsle")
    isle_col = make_collision(isle, "drowned_isle", 0.5)      # the rock itself, halved (walked on as drawn)
    # the tower: dressed masonry walls, the rest as parts
    plan, end_th = stair_plan()
    P = Parts()
    Pc = Parts()
    L.mason_begin(4202)
    slope = build_tower(P, Pc, rnd, plan)
    tower = finish(P, "DrownedTower") + L.mason_end("DrownedTower")
    tip_slates(tower, slope)
    for o in tower:
        if o.name.endswith("__glow"):
            o.name = "window__glow"
            o.data.materials.clear()
            o.data.materials.append(bpy.data.materials["glow"])
    col = col_collision(Pc, "drowned_tower")
    lean(tower + [col])
    far = build_far(slope)
    # the points the game places things at, after the lean (drowned_tower.gd's consts)
    win_c = leant((math.cos(WIN_TH) * 3.05, math.sin(WIN_TH) * 3.05, WIN_Z))
    lamp = leant((0.0, 0.0, 22.4))
    chest = leant((math.cos(math.radians(222.0)) * 2.0, math.sin(math.radians(222.0)) * 2.0, FLOOR))
    table = leant((1.2, 1.0, FLOOR + 0.82))
    l2 = [p for p in plan if p[3] == "landing"][1]
    lm = (l2[0] + l2[1]) * 0.5
    page = leant((math.cos(lm) * 2.3, math.sin(lm) * 2.3, l2[2] + 0.5))
    door = leant((0.0, -3.4, TOP))
    print("TOWER_POINTS window %s lamp %s chest %s table %s stair_page %s door %s" % tuple(
        "(%.2f, %.2f, %.2f)" % tuple(to_game(p)) for p in (win_c, lamp, chest, table, page, door)))
    print("TOWER_STAIR %d treads, last at th %.1f deg, landings at %s" % (len(plan), math.degrees(end_th), [round(p[2], 2) for p in plan if p[3] == "landing"]))
    export(isle + tower + [col, isle_col], os.path.join(OUT, "drowned_tower.glb"), "drowned_tower")
    # the far silhouette: its own file, meshes at the root, the vertex colour the only colour
    bpy.ops.object.select_all(action='DESELECT')
    export(far, os.path.join(OUT, "drowned_tower_far.glb"), "drowned_tower_far")
    preview(isle + tower, "drowned_tower", [((-34, -40, 14), (0, 0, 12), 40), ((30, -22, 6), (0, 0, 14), 42), ((0, -24, 3), (0, -3, 3), 50),
                                            ((22, 26, 30), (0, 0, 16), 36), ((1.0, -1.6, 22.2), (2.5, -2.5, 21.4), 80)])


def asset_causeway():
    """Origin at the island's south shore point (SHORE_R from its middle) at the water line; local +Z (Blender -Y) toward the
    lake's south shore, 32.5 m."""
    reset()
    os.makedirs(OUT, exist_ok=True)
    rnd = L.rnd_for(4203)
    P = Parts()
    Pc = Parts()
    y = -0.6
    k = 0
    fallen = {9, 15, 22, 27}
    while y > -32.5:
        k += 1
        w = rnd.uniform(1.6, 2.4)
        gap = rnd.uniform(0.9, 1.3)
        if k in fallen:
            y -= 2.0                                    # a stone gone: the long jump
            continue
        cx = rnd.uniform(-0.6, 0.6) + 0.5 * math.sin(y * 0.09)
        c = (cx, y - w * 0.5, 0.0)
        # a stone on its pillar: the top 0.35 over the water, the pillar down to -4 (planted in the bed)
        L.rock_lump(P, "stone", (c[0], c[1], 0.12), (w, w * rnd.uniform(0.8, 1.0), 0.5), rnd, seg=(9, 4))
        L.dbox(P, "ashlar", (c[0], c[1], -3.6), (w * 0.7, w * 0.62, 7.2), yaw=rnd.uniform(0, 3), bevel=0.08, warp=0.05)   # down past the bed
        box(Pc, "stone", (c[0], c[1], 0.05), (w * 0.92, w * 0.82, 0.6))
        y -= w + gap
    # the mooring post and the half-sunk punt at the island end
    cyl(P, "timber", (1.6, -0.8, -5.0), (1.6, -0.8, 1.3), 0.14, 0.12, seg=8)
    cyl(P, "iron", (1.6, -0.8, 1.0), (1.6, -0.8, 1.08), 0.2, seg=8)
    pc = Vector((2.9, -2.6, -0.25))
    box(P, "timber", (pc.x, pc.y, pc.z), (1.2, 3.6, 0.08), yaw=0.25, roll=0.18)
    for s in (-1, 1):
        box(P, "timber", (pc.x + s * 0.58, pc.y, pc.z + 0.22), (0.06, 3.6, 0.45), yaw=0.25, roll=0.18)
    cw = finish(P, "Causeway") + L.mason_end("Causeway")
    col = col_collision(Pc, "drowned_causeway")
    export(cw + [col], os.path.join(OUT, "drowned_causeway.glb"), "drowned_causeway")
    preview(cw, "drowned_causeway", [((-14, 6, 5), (0, -18, 0), 40)])


ASSETS = {"tower": asset_tower, "causeway": asset_causeway}
for k, fn in ASSETS.items():
    if not ONLY or k in ONLY:
        fn()
