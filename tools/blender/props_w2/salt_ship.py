"""THE SALT SHIP (wave 2): the Order's two-masted salt merchantman, 44 m, stranded on the White Pans, as a hero model
(art/models/props_w2/salt_ship.glb) in place of salt_ship.gd's kit boxes.

  the hull     the old builder's lines (_gun/_ww/_sec: 22 stations, the sheer rising to bow and stern), now laid as real
               work: a keel, a stem curving up at the bow and a sternpost, sawn frames (ribs) every station, ten strakes of
               planking a side with wales, planks rotted out high up so the frames show through, a breach in the low
               bulwark (the ramp's way in), tar-black below and a salt crust creeping up from the flats
  the deck     planking fore and aft along the sheer, the hatch's coaming open on the hold (a stair down, a floor, casks),
               bulwarks with stanchions and a cap rail, bitts, a capstan, the stern castle (cabin, lit stern windows,
               a door, a roof deck with rails and a stair up, the sternpost lantern pole and its cresset)
  the masts    the mainmast standing to 12.5 m with its yard and a torn sail (w2c: it moves in the weather's wind), shrouds
               with ratlines and stays to the bowsprit and the stern, loose lines hanging (free in the wind), the masthead
               lamp; the foremast snapped off 4 m up, splinters and fallen spar on the deck
  the ground   salt drifts banked against the low side, timber shores under the high side, the plank gangway and its
               trestles up to the breach, the anchor cable run out to an anchor sunk in the salt
Frame: the ship's own (salt_ship.gd _w: x across, y up, z along, bow +z) BEFORE the heel and trim; the game places the glb at
Transform3D(rot, base). Ground features are authored level in the world and carried into the ship's frame (ROT0 inverse).
Collision (salt_ship-colonly): the hull, the keel, the deck, the hold floor, the stairs as ramps, the castle, the mast, the
gangway: the builder's solids. The lamps, the cresset's fire, the chests, the windows' spill are the code's (salt_ship.gd).

  tools/blender/run_guarded.sh blender -b -P tools/blender/props_w2/salt_ship.py -- [--review DIR]
"""
import bpy
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector, Matrix
import w2_lib as L

REVIEW = L.arg("--review", "")
N, HALF_LEN, LEVELS, ROLL, PITCH = 22, 22.0, 4, 0.16, -0.05
ROT0 = Matrix.Rotation(ROLL, 3, 'Z') @ Matrix.Rotation(PITCH, 3, 'X')      # Godot frame
IROT0 = ROT0.inverted()
C = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))                             # Godot -> Blender
TIM, IRON, CLOTH, SALT, ROPE = "w2s_timber", "w2s_iron", "w2c_cloth", "w2s_daub", "w2c_timber"
rng = random.Random(5233)


def gun(s):
    return 5.8 + (3.0 * s * s if s < 0.0 else 2.2 * s * s)


def ww(s):
    # (30 Nov, the assets audit ART-13: 3.2 / 2.4 kept nearly the full beam over most of the length, a barge's plan; a finer entry and
    # run now. core/world/realm/wonders/r39/salt_ship.gd _ww is the same formula: change both)
    e = 2.0 if s < 0.0 else 1.7
    return 5.4 * max(0.0, 1.0 - abs(s) ** e) ** 0.55


def sec(s, f):
    return (ww(s) * (0.16 + 0.84 * f ** 0.6), f * gun(s))


def half_at(s, y):
    """The hull's half width at height y over the keel, at station s."""
    return sec(s, min(y / gun(s), 1.0))[0]


def yd(s):
    return 0.78 * gun(s)


def B(p):
    p = Vector(p)
    return Vector((p.x, -p.z, p.y))


def pt(s, f, sx):
    a = sec(s, f)
    return Vector((sx * a[0], a[1], s * HALF_LEN))


def gbox(P, key, c, size, R=None, bevel=0.0):
    L.box(P, key, B(c), size, C @ (R if R is not None else Matrix.Identity(3)), bevel)


def gbeam(P, key, a, b, w, h=None, up=(0, 1, 0)):
    L.beam(P, key, B(a), B(b), w, h, up=B(up))


def gtube(P, key, pts, radii, sides=8, cap=True, free=None):
    L.tube(P, key, [B(p) for p in pts], radii, sides, cap, free)


def level(g):
    """A point given level in the world (relative to base, yaw-free) -> the ship's frame."""
    return IROT0 @ Vector(g)


# --- ground height in the yaw-free frame: the flats are 0.28 m over the keel's lowest point (salt_ship.gd base) ----
LOW = min((ROT0 @ Vector((sx * sec(-1.0 + 2.0 * i / N, 0.0)[0], 0.0, (-1.0 + 2.0 * i / N) * HALF_LEN))).y
          for i in range(N + 1) for sx in (-1.0, 0.0, 1.0))
GROUND = 0.28 + LOW


def stairs_col(Pc, lo, hi, width):
    """The kit's stair collision (oss_kit.gd stairs): a ramp through the middle of the treads, a slab at the head. Godot frame."""
    lo, hi = Vector(lo), Vector(hi)
    run = Vector((hi.x - lo.x, 0, hi.z - lo.z))
    d = run.normalized()
    side = d.cross(Vector((0, 1, 0))).normalized()
    n = max(1, int(round(run.length / 0.9)))
    tread = run.length / n
    back = d * (tread * 0.5)
    lo2, hi2 = lo - back, hi - back
    f = (hi2 - lo2).normalized()
    u = side.cross(f).normalized()
    if u.y < 0:
        u = -u
    R = Matrix((side, u, f)).transposed()
    gbox(Pc, "col", (lo2 + hi2) * 0.5 - u * 0.15, (width, 0.3, (hi2 - lo2).length), R)
    Rb = Matrix((side, Vector((0, 1, 0)), d)).transposed()
    gbox(Pc, "col", hi - back * 0.5 + Vector((0, -0.15, 0)), (width, 0.3, tread * 0.5 + 0.04), Rb)


def stairs_vis(P, key, lo, hi, width, steps, base_y=None, frame=None):
    lo, hi = Vector(lo), Vector(hi)
    run = Vector((hi.x - lo.x, 0, hi.z - lo.z))
    d = run.normalized()
    side = d.cross(Vector((0, 1, 0))).normalized()
    tread = run.length / steps
    rise = (hi.y - lo.y) / steps
    R = Matrix((side, Vector((0, 1, 0)), d)).transposed()
    for i in range(steps):
        top = lo.y + rise * (i + 1)
        c = lo + d * (tread * (i + 0.5))
        gbox(P, key, (c.x, top - 0.05, c.z), (width, 0.1, tread + 0.03), R, bevel=0.01)
    # the stringers
    for sx in (-1, 1):
        a = lo + side * (sx * width * 0.5) + Vector((0, -0.05, 0))
        b = hi + side * (sx * width * 0.5) + Vector((0, -0.05, 0))
        gbeam(P, key, a, b, 0.08, 0.3, up=tuple(Vector((0, 1, 0))))


# =============================================================================================================
def hull(P, Pc):
    strakes = 10
    lost = set()
    for i in range(3, N - 3):
        for j in range(4, strakes):
            if rng.random() < (0.12 if j < strakes - 2 else 0.2):
                lost.add((i, j))
    for sx in (-1, 1):
        for j in range(strakes):
            f0, f1 = j / strakes, (j + 1) / strakes
            for i in range(N * 2):
                s0 = -1.0 + 2.0 * i / (N * 2)
                s1 = -1.0 + 2.0 * (i + 1) / (N * 2)
                if (i // 2, j) in lost and sx > 0 or ((i // 2, j) in lost and sx < 0 and j > 5):
                    continue
                zc = (s0 + s1) * 0.5 * HALF_LEN
                if sx < 0 and j >= strakes - 3 and -11.0 < zc < -5.0:
                    continue                                       # the breach in the low bulwark
                # a plank: the strip between f0..f1 from s0 to s1, 0.08 thick, the faces' corners pulled in a hair (a seam)
                a0, b0, c0, d0 = pt(s0, f0 + 0.004, sx), pt(s1, f0 + 0.004, sx), pt(s1, f1 - 0.004, sx), pt(s0, f1 - 0.004, sx)
                nrm = (b0 - a0).cross(d0 - a0).normalized() * (1 if sx > 0 else -1)
                if nrm.x * sx < 0:
                    nrm = -nrm
                th = 0.08 if j not in (3, 7) else 0.16                 # the wales: two thick strakes
                outer = [a0 + nrm * th, b0 + nrm * th, c0 + nrm * th, d0 + nrm * th]
                bm = P.of(TIM)
                vs = [bm.verts.new(B(p)) for p in [a0, b0, c0, d0] + outer]
                for q in ((4, 5, 6, 7), (3, 2, 1, 0), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
                    bm.faces.new([vs[k] for k in q])
        # the collision hull: the station grid's outer surface (the breach left open)
        for i in range(N):
            for j in range(LEVELS):
                s0, s1 = -1.0 + 2.0 * i / N, -1.0 + 2.0 * (i + 1) / N
                zc = (s0 + s1) * 0.5 * HALF_LEN
                if sx < 0 and j >= LEVELS - 1 and -11.0 < zc < -5.0:
                    continue
                f0, f1 = j / LEVELS, (j + 1) / LEVELS
                bm = Pc.of("col")
                vs = [bm.verts.new(B(p)) for p in (pt(s0, f0, sx), pt(s1, f0, sx), pt(s1, f1, sx), pt(s0, f1, sx))]
                bm.faces.new(vs)
    # frames (ribs) every station: sawn timbers following the section inside the planking, rising above the bulwark a little
    for i in range(1, N):
        s = -1.0 + 2.0 * i / N
        for sx in (-1, 1):
            pts = [pt(s, f, sx) * 0.985 + Vector((0, 0.0, 0)) for f in (0.0, 0.15, 0.32, 0.5, 0.68, 0.85, 1.0)]
            pts[-1] = pts[-1] + Vector((0, 0.3, 0))
            gtube(P, TIM, pts, [0.16, 0.15, 0.14, 0.13, 0.12, 0.12, 0.1], sides=5)
    # keel, stem, sternpost
    kp = [pt(-1.0 + 2.0 * i / N, 0.0, 0) - Vector((0, 0.25, 0)) for i in range(N + 1)]
    for a, b in zip(kp[:-1], kp[1:]):
        gbeam(P, TIM, a, b, 0.5, 0.5)
        gbeam(Pc, "col", a, b, 0.5, 0.5)
    stem = [kp[-1], kp[-1] + Vector((0, 2.0, 0.9)), kp[-1] + Vector((0, 4.5, 1.6)), pt(1.0, 1.0, 0) + Vector((0, 0.9, 0.6))]
    gtube(P, TIM, stem, [0.28, 0.26, 0.24, 0.2], sides=6)
    stern = [kp[0], kp[0] + Vector((0, 3.0, -0.4)), pt(-1.0, 1.0, 0) + Vector((0, 1.0, -0.6))]
    gtube(P, TIM, stern, [0.3, 0.28, 0.24], sides=6)
    # the bowsprit and its gammoning
    bow = pt(1.0, 1.0, 0)
    gtube(P, TIM, [bow - Vector((0, 1.0, 0)), bow + Vector((0, 1.3, 3.5)), bow + Vector((0, 2.6, 7.0))], [0.4, 0.3, 0.18], sides=8)
    for k in range(5):
        c = bow + Vector((0, 0.1 + k * 0.05, 0.6 + k * 0.12))
        gtube(P, ROPE, [c + Vector((math.cos(a) * 0.42, math.sin(a) * 0.42, 0)) for a in [math.tau * q / 8 for q in range(9)]], [0.03] * 9, sides=4, cap=False)


def deck(P, Pc, Pw):
    # the deck: planks along the length, laid station by station following the sheer; the hatch open; a rotted gap forward
    for i in range(N):
        if i in (10, 11) or i == N - 2:
            continue
        sa, sb = -1.0 + 2.0 * i / N, -1.0 + 2.0 * (i + 1) / N
        ya, yb = yd(sa), yd(sb)
        za, zb = sa * HALF_LEN, sb * HALF_LEN
        wd = sec((sa + sb) * 0.5, 0.78)[0] - 0.25
        ang = -math.atan2(yb - ya, zb - za)
        R = Matrix.Rotation(ang, 3, 'X')
        cen = Vector((0, (ya + yb) * 0.5 - 0.14, (za + zb) * 0.5))
        gbox(Pc, "col", cen, (wd * 2.0, 0.28, (zb - za) + 0.06), R)
        n = max(2, int(wd * 2.0 / 0.24))
        for k in range(n):
            if i >= N - 4 and rng.random() < 0.3:
                continue
            x = -wd + (k + 0.5) * wd * 2.0 / n
            gbox(P, TIM, cen + Vector((x, 0.1, 0)), (wd * 2.0 / n - 0.012, 0.08, (zb - za) + 0.05), R)
        gbox(P, TIM, cen + Vector((0, -0.1, 0)), (wd * 2.0, 0.12, (zb - za) + 0.04), R)            # the deck beams under
    # the hatch's coaming, a broken grating leaning on it
    hc = Vector((0, yd(0.0) + 0.2, 0))
    for sz in (-1, 1):
        gbox(P, TIM, hc + Vector((0, 0, sz * 2.1)), (3.6, 0.5, 0.2), bevel=0.02)
    for sx in (-1, 1):
        gbox(P, TIM, hc + Vector((sx * 1.9, 0, 0)), (0.2, 0.5, 4.2), bevel=0.02)
    for k in range(7):
        gbox(P, TIM, hc + Vector((2.6, 0.5 + k * 0.0, -1.5 + k * 0.45)), (1.4, 0.05, 0.07), Matrix.Rotation(-0.5, 3, 'Z'))
    # the hold: its floor, the stair down, casks
    for i in range(3, N - 3):
        sa, sb = -1.0 + 2.0 * i / N, -1.0 + 2.0 * (i + 1) / N
        wd = min(half_at(sa, 1.08), half_at(sb, 1.08)) - 0.1      # at the boards' lower edge and the narrow end
        cen = Vector((0, 1.2, (sa + sb) * 0.5 * HALF_LEN))
        gbox(Pc, "col", cen, (wd * 2.0, 0.24, 2.0 * HALF_LEN / N + 0.05))
        n = max(2, int(wd * 2.0 / 0.3))
        for k in range(n):
            x = -wd + (k + 0.5) * wd * 2.0 / n
            gbox(P, TIM, cen + Vector((x, 0.0, 0)), (wd * 2.0 / n - 0.015, 0.24, 2.0 * HALF_LEN / N + 0.04))
    lo, hi = Vector((0, 1.35, -9.5)), Vector((0, yd(0.0) - 0.05, 1.9))
    stairs_vis(P, TIM, lo, hi, 2.0, 12)
    stairs_col(Pc, lo, hi, 2.0)
    for i in range(6):
        bz = -6.0 - 2.2 * i if i < 3 else 6.0 + 2.2 * (i - 3)
        bxx = (-1.0 if i % 2 == 0 else 1.0) * (half_at(bz / HALF_LEN, 1.35) - 0.75)      # clear of the planking
        cask(P, Vector((bxx, 1.35, bz)), 1.4, 0.62)
        L.cyl(Pc, "col", B((bxx, 1.35, bz)), B((bxx, 2.75, bz)), 0.62, seg=8)
    # bulwark stanchions and the cap rail along both sides (the breach left open)
    for i in range(N):
        for sx in (-1, 1):
            s0, s1 = -1.0 + 2.0 * i / N, -1.0 + 2.0 * (i + 1) / N
            zc = (s0 + s1) * 0.5 * HALF_LEN
            if sx < 0 and -11.5 < zc < -4.5:
                continue
            a, b = pt(s0, 1.0, sx) + Vector((0, 0.32, 0)), pt(s1, 1.0, sx) + Vector((0, 0.32, 0))
            gbeam(P, TIM, a, b, 0.42, 0.14)
            gbeam(P, TIM, pt(s0, 0.92, sx), a, 0.14, 0.14)
    # bitts and the capstan
    for z in (6.5, -3.8):
        for sx in (-0.7, 0.7):
            base = Vector((sx, yd(z / HALF_LEN), z))
            gbox(P, TIM, base + Vector((0, 0.45, 0)), (0.3, 0.9, 0.3), bevel=0.03)
        gbox(P, TIM, Vector((0, yd(z / HALF_LEN) + 0.7, z)), (1.8, 0.22, 0.24), bevel=0.02)
    cz = 10.5
    cb = Vector((0, yd(cz / HALF_LEN), cz))
    gtube(P, TIM, [cb, cb + Vector((0, 0.5, 0)), cb + Vector((0, 0.9, 0)), cb + Vector((0, 1.1, 0))], [0.5, 0.36, 0.42, 0.5], sides=12)
    for k in range(6):
        a = math.tau * k / 6
        gbeam(P, TIM, cb + Vector((0, 1.0, 0)), cb + Vector((math.cos(a) * 1.4, 1.0, math.sin(a) * 1.4)), 0.08, 0.08)
    # crates and casks on deck (the old builder's stores)
    for q in ((-2.8, 6.0), (3.0, 7.5), (-3.1, -4.0)):
        cask(P, Vector((q[0], yd(q[1] / HALF_LEN), q[1])), 0.9, 0.36, lying=(q[0] > 0))
    for (x, z, yaw, s) in ((2.6, 8.8, 0.2, 1.0), (2.7, 8.8, 0.6, 0.7), (-2.9, -6.8, -0.3, 0.85)):
        crate(P, Vector((x, yd(z / HALF_LEN) + (0.9 if s < 0.8 else 0.0), z)), yaw, s)


def cask(P, base, h, r, lying=False):
    if lying:
        a, b = base + Vector((-h / 2, r, 0)), base + Vector((h / 2, r, 0))
    else:
        a, b = base, base + Vector((0, h, 0))
    ax = (b - a)
    pts = [a + ax * t for t in (0.0, 0.12, 0.5, 0.88, 1.0)]
    gtube(P, TIM, pts, [r * 0.86, r * 0.95, r, r * 0.95, r * 0.86], sides=12)
    for t in (0.12, 0.88):
        c = a + ax * t
        gtube(P, IRON, [c - ax.normalized() * 0.03, c + ax.normalized() * 0.03], [r * 0.97, r * 0.97], sides=12, cap=False)


def crate(P, c, yaw, s):
    R = Matrix.Rotation(yaw, 3, 'Y')
    e = 0.9 * s
    gbox(P, TIM, c + Vector((0, e / 2, 0)), (e, e, e), R, bevel=0.02)
    for sy in (0.06, e - 0.06):
        gbox(P, TIM, c + Vector((0, sy, 0)), (e + 0.03, 0.08, e + 0.03), R)


def castle(P, Pc, Pw):
    y0 = yd(-0.68)
    yc = y0 + 2.5
    wd = sec(-0.68, 0.78)[0] - 0.3
    # the roof deck (planked), its beams, the front wall with a door, the side walls hidden in the hull
    gbox(Pc, "col", (0, yc - 0.15, -16.7), (wd * 2.0, 0.3, 10.0))
    n = int(wd * 2.0 / 0.24)
    for k in range(n):
        x = -wd + (k + 0.5) * wd * 2.0 / n
        gbox(P, TIM, (x, yc - 0.06, -16.7), (wd * 2.0 / n - 0.012, 0.1, 10.0))
    for z in range(-21, -11, 2):
        gbox(P, TIM, (0, yc - 0.24, z), (wd * 2.0, 0.18, 0.2))
    for sx in (-1, 1):
        c = (sx * (wd * 0.5 + 0.5), (y0 + yc) * 0.5, -11.7)
        gbox(Pc, "col", c, (wd - 1.0, yc - y0, 0.3))
        nb = int((wd - 1.0) / 0.25)
        for k in range(nb):
            x = sx * (1.0 + (k + 0.5) * (wd - 1.0) / nb)
            gbox(P, TIM, (x, (y0 + yc) * 0.5, -11.7), ((wd - 1.0) / nb - 0.01, yc - y0, 0.12))
        gbox(P, TIM, (sx * 0.9, (y0 + yc) * 0.5, -11.62), (0.2, yc - y0, 0.22), bevel=0.02)
    gbox(Pc, "col", (0, yc - 0.45, -11.7), (1.6, 0.5, 0.35))
    gbox(P, TIM, (0, yc - 0.45, -11.62), (1.9, 0.4, 0.2), bevel=0.02)
    # the door, ajar
    hinge = Vector((-0.8, y0, -11.7))
    R = Matrix.Rotation(-0.9, 3, 'Y')
    for k in range(4):
        gbox(P, TIM, hinge + R @ Vector((0.2 + k * 0.4, 1.0, 0)), (0.38, 1.95, 0.06), R)
    # the stern windows (lit: the crew's lamps still burn), their frames, and the stern's carved board
    # (1 Dec, Luke's screenshot: each was one 1.4 x 1.1 m slab of the bright window glow flush with its frame: a flat orange board.
    # Now a real window: a reveal 0.26 m deep with a dark cabin wall behind, a sill and a head, iron cames over 3 x 4 small panes of
    # dim warm glass (w2e_pane) set back in the reveal, the timber frame and mullion in front)
    for sx in (-1.0, 0.0, 1.0):
        c = Vector((sx * 2.4, y0 + 0.9 + 0.6, -21.1))
        z_out, z_in = -0.14, 0.12                                  # the frame's face (stern side, -z) and the glass plane
        for dx in (-0.75, 0.75):                                   # the reveal's jambs, head and sill board
            gbox(P, TIM, c + Vector((dx, 0, (z_out + 0.3) * 0.5)), (0.06, 1.2, 0.3 - z_out))
        gbox(P, TIM, c + Vector((0, 0.6, (z_out + 0.3) * 0.5)), (1.56, 0.06, 0.3 - z_out))
        gbox(P, TIM, c + Vector((0, -0.6, (z_out + 0.3) * 0.5)), (1.56, 0.06, 0.3 - z_out))
        gbox(P, "w2s_iron", c + Vector((0, 0, 0.3)), (1.5, 1.14, 0.03))          # the cabin's dark back, never the void
        gbox(P, TIM, c + Vector((0, -0.7, z_out - 0.05)), (1.75, 0.08, 0.22), bevel=0.015)   # the sill, standing proud
        gbox(P, TIM, c + Vector((0, 0.7, z_out - 0.02)), (1.7, 0.12, 0.16), bevel=0.015)     # the head
        for dx in (-0.72, 0.72):
            gbox(P, TIM, c + Vector((dx, 0, z_out)), (0.1, 1.3, 0.12), bevel=0.012)
        for dy in (-0.6, 0.6):
            gbox(P, TIM, c + Vector((0, dy, z_out)), (1.5, 0.1, 0.12), bevel=0.012)
        gbox(P, TIM, c + Vector((0, 0, z_out + 0.01)), (0.07, 1.1, 0.09), bevel=0.01)       # the mullion
        for i in range(3):                                         # the panes, each its own, a little uneven
            for j in range(4):
                pc = c + Vector((-0.47 + 0.47 * i, -0.41 + 0.273 * j, z_in + 0.004 * ((i + j) % 2)))
                gbox(Pw, "w2e_pane", pc, (0.43, 0.25, 0.012))
        for i in range(4):                                         # the cames: lead / iron strips over the panes' joints
            gbox(P, "w2s_iron", c + Vector((-0.705 + 0.47 * i, 0, z_in - 0.012)), (0.025, 1.1, 0.02))
        for j in range(5):
            gbox(P, "w2s_iron", c + Vector((0, -0.546 + 0.273 * j, z_in - 0.012)), (1.42, 0.025, 0.02))
    gbox(P, TIM, (0, y0 + 2.4, -21.3), (wd * 2.0, 0.5, 0.18), bevel=0.03)
    # a bunk, a table inside
    gbox(P, TIM, (-2.2, y0 + 0.45, -19.4), (2.0, 0.9, 1.0), bevel=0.02)
    gbox(Pc, "col", (-2.2, y0 + 0.45, -19.4), (2.0, 0.9, 1.0))
    gbox(P, TIM, (0.4, y0 + 0.75, -17.6), (1.6, 0.08, 0.9))
    for sx in (-0.7, 0.7):
        for sz in (-0.35, 0.35):
            gbox(P, TIM, (0.4 + sx, y0 + 0.37, -17.6 + sz), (0.08, 0.74, 0.08))
    # the stair up to the roof deck, and its rails
    lo, hi = Vector((2.6, y0 + 0.05, -6.0)), Vector((2.6, yc, -11.8))
    stairs_vis(P, TIM, lo, hi, 1.8, 7)
    stairs_col(Pc, lo, hi, 1.8)
    for sx in (-1, 1):
        gbeam(P, TIM, (sx * (wd - 0.1), yc + 0.9, -11.8), (sx * (wd - 0.1), yc + 0.9, -21.0), 0.14, 0.14)
        for q in range(5):
            gbox(P, TIM, (sx * (wd - 0.1), yc + 0.45, -12.5 - 2.1 * q), (0.14, 0.9, 0.14))
    # the sternpost lantern: a pole, an iron cresset on it (the fire is the code's)
    top = Vector((0, yc + 5.6, -20.4))
    gtube(P, TIM, [Vector((0, yc, -20.4)), top], [0.28, 0.2], sides=8)
    cresset(P, top + Vector((0, 0.1, 0)), 0.65)


def cresset(P, c, r):
    """An iron fire-basket: a ring of bars flaring up from a dish."""
    for k in range(10):
        a = math.tau * k / 10
        p0 = c + Vector((math.cos(a) * r * 0.45, 0.0, math.sin(a) * r * 0.45))
        p1 = c + Vector((math.cos(a) * r, 0.7 * r, math.sin(a) * r))
        gbeam(P, IRON, p0, p1, 0.04, 0.04)
    gtube(P, IRON, [c + Vector((math.cos(a) * r, 0.7 * r, math.sin(a) * r)) for a in [math.tau * q / 16 for q in range(17)]], [0.03] * 17, sides=4, cap=False)
    gtube(P, IRON, [c + Vector((0, -0.08, 0)), c + Vector((0, 0.05, 0))], [r * 0.5, r * 0.45], sides=12)


def masts(P, Pc, Pw):
    s = 0.28
    base_p = Vector((0, yd(s), s * HALF_LEN))
    top = Vector((0, yd(s) + 12.5, s * HALF_LEN + 0.6))
    gtube(P, TIM, [base_p, base_p.lerp(top, 0.5), top], [0.4, 0.32, 0.21], sides=12)
    L.cyl(Pc, "col", B(base_p), B(top), 0.4, 0.21, seg=8)
    gtube(P, TIM, [base_p + Vector((0, 0.1, 0)), base_p + Vector((0, 3.0, 0))], [0.55, 0.45], sides=12)      # the partners
    for t in (0.18, 0.4, 0.62):                                                                                  # iron hoops
        c = base_p.lerp(top, t)
        gtube(P, IRON, [c - Vector((0, 0.05, 0)), c + Vector((0, 0.05, 0))], [0.37 - 0.15 * t] * 2, sides=12, cap=False)
    # the top: a crosstree and the masthead lamp's iron
    gbox(P, TIM, top + Vector((0, -0.6, 0)), (2.4, 0.18, 0.5), bevel=0.02)
    gbox(P, IRON, top + Vector((0, 0.1, 0)), (0.9, 0.16, 0.9))
    lamp(P, top + Vector((0, 0.2, 0)), 0.42)
    # the yard, slung a little askew, and the torn sail hanging from it
    yard_c = Vector((0, yd(s) + 9.6, s * HALF_LEN + 0.4))
    ya, yb = yard_c - Vector((5.0, 0, 0)), yard_c + Vector((4.2, 0.7, 0))
    gtube(P, TIM, [ya, (ya + yb) * 0.5 + Vector((0, 0.05, 0)), yb], [0.14, 0.22, 0.12], sides=8)
    for k in range(3):
        px = -3.4 + 3.2 * k
        h = 4.8 - 1.3 * (k % 2) - (1.2 if k == 2 else 0.0)
        a = (ya.lerp(yb, (px + 5.0) / 9.2)) + Vector((0, -0.15, 0))
        wdt = 2.7
        seed = k * 7.0

        def warp(u, v, seed=seed, h=h):
            return Vector((0, 0, 0.35 * math.sin(u * 3.1 + seed) * v + 0.25 * v * v))

        def keep(u, v, k=k):
            ragged = 0.82 + 0.18 * math.sin(u * 23.0 + k * 4.0) * math.cos(u * 9.0)
            hole = (u - 0.6) ** 2 + (v - 0.45) ** 2 < 0.02 and k == 1
            return v < ragged and not hole

        L.grid_sheet(P, CLOTH, B(a), B(Vector((wdt, 0, 0))), B(Vector((0, -h, 0))), 22, 26, warp=lambda u, v, w_=warp: B(w_(u, v)),
                     free=lambda u, v: min(1.0, v * 1.2), keep=keep)
    # shrouds with ratlines to the chainplates on the gunwale, stays fore and aft
    i_m = int(N * (s + 1.0) * 0.5)
    for sx in (-1, 1):
        feet = [pt(-1.0 + 2.0 * (i_m + 1 + q) / N, 1.0, sx) + Vector((0, 0.3, 0)) for q in (-3, -2, -1, 0)]
        for ft in feet:
            gtube(P, ROPE, [top - Vector((0, 0.5, 0)), ft], [0.05, 0.05], sides=5, cap=False)
            gbox(P, IRON, ft + Vector((sx * 0.1, -0.4, 0)), (0.06, 0.8, 0.12))
        for r in range(1, 14):
            t = r / 14
            a = (top - Vector((0, 0.5, 0))).lerp(feet[0], t)
            b = (top - Vector((0, 0.5, 0))).lerp(feet[-1], t)
            if rng.random() < 0.85:
                gtube(P, ROPE, [a, b], [0.022, 0.022], sides=4, cap=False)
    for end, sag in ((Vector((0, 8.0, 21.0)) + pt(1.0, 1.0, 0) * 0 + Vector((0, 0, 4.0)), 0.8), (Vector((0, yd(-0.68) + 2.5 + 4.6, -20.4)), 1.0)):
        pts = [top.lerp(end, t) - Vector((0, sag * 4 * t * (1 - t), 0)) for t in [q / 10 for q in range(11)]]
        gtube(P, ROPE, pts, [0.06] * 11, sides=5, cap=False)
    # loose lines hanging from the yard (free in the wind)
    for q in range(4):
        a = ya.lerp(yb, 0.15 + 0.23 * q)
        n = 8
        pts = [a + Vector((0.1 * math.sin(t * 3 + q), -t * (3.0 + q * 0.8), 0.15 * t)) for t in [j / n for j in range(n + 1)]]
        gtube(P, ROPE, pts, [0.03] * (n + 1), sides=4, free=[j / n for j in range(n + 1)])
    # the foremast: snapped 4 m up, splinters, its upper length fallen across the deck
    fs = 0.62
    fb = Vector((0, yd(fs), fs * HALF_LEN))
    gtube(P, TIM, [fb, fb + Vector((0, 3.6, 0))], [0.36, 0.33], sides=12)
    L.cyl(Pc, "col", B(fb), B(fb + Vector((0, 3.6, 0))), 0.36, 0.33, seg=8)
    for k in range(7):
        a = math.tau * k / 7
        b0 = fb + Vector((math.cos(a) * 0.25, 3.5, math.sin(a) * 0.25))
        gtube(P, TIM, [b0, b0 + Vector((math.cos(a) * 0.05, 0.4 + 0.5 * rng.random(), math.sin(a) * 0.05))], [0.08, 0.005], sides=4)
    fall_a = Vector((-1.2, yd(0.48) + 0.4, 0.48 * HALF_LEN))
    fall_b = Vector((3.2, yd(0.3) + 1.8, 0.3 * HALF_LEN - 1.0))
    gtube(P, TIM, [fall_a, fall_b, fall_b + (fall_b - fall_a) * 0.6 + Vector((0, -1.2, 0))], [0.3, 0.26, 0.2], sides=10)


def lamp(P, c, s):
    """A ship's lantern: iron frame, glass, a flame (w2e: the code's lamp light stands in it)."""
    gbox(P, IRON, c + Vector((0, 0.02, 0)), (s * 0.7, 0.04, s * 0.7))
    for sx in (-1, 1):
        for sz in (-1, 1):
            gbeam(P, IRON, c + Vector((sx * s * 0.3, 0.02, sz * s * 0.3)), c + Vector((sx * s * 0.28, s * 1.1, sz * s * 0.28)), 0.03, 0.03)
    for k in range(6):
        a0, a1 = math.tau * k / 6, math.tau * (k + 1) / 6
        r = s * 0.27
        q = [Vector((math.cos(a0) * r, 0.05, math.sin(a0) * r)), Vector((math.cos(a1) * r, 0.05, math.sin(a1) * r)),
             Vector((math.cos(a1) * r, s * 1.0, math.sin(a1) * r)), Vector((math.cos(a0) * r, s * 1.0, math.sin(a0) * r))]
        L.quad(P, "w2e_glass", *[B(c + v) for v in q], two_sided=True)
    gtube(P, "w2e_flame", [c + Vector((0, 0.1, 0)), c + Vector((0, s * 0.35, 0)), c + Vector((0, s * 0.6, 0))], [0.02, 0.06, 0.004], sides=6)
    pyr = [[B(c + Vector((math.cos(a) * r, y, math.sin(a) * r))) for a in [math.pi / 4 + math.tau * q / 4 for q in range(4)]] for r, y in ((s * 0.48, s * 1.1), (s * 0.08, s * 1.45))]
    L.ring_loft(P, IRON, pyr)


def ground(P, Pc):
    """The flats' share: drifts, shores, the gangway and its trestles, the anchor cable and the anchor (level in the world)."""
    G = GROUND
    # salt drifts banked against the low side (lumpy, wind-scalloped mounds)
    for q in range(26):
        s = rng.uniform(-0.85, 0.85)
        sx = -1.0 if rng.random() < 0.7 else 1.0
        x = sx * (sec(s, 0.2)[0] + rng.uniform(0.2, 3.0))
        g = ROT0 @ Vector((x, 0, s * HALF_LEN))
        g.y = G
        r = (rng.uniform(1.4, 3.8), rng.uniform(0.5, 1.5), rng.uniform(1.2, 2.8))
        bm = P.of(SALT)
        import bmesh
        M = Matrix.Translation(B(level(g))) @ (C @ IROT0 @ Matrix.Rotation(rng.uniform(0, math.tau), 3, 'Y')).to_4x4() @ Matrix.Diagonal((r[0], r[1], r[2], 1.0))
        res = bmesh.ops.create_uvsphere(bm, u_segments=10, v_segments=6, radius=1.0, matrix=M)
        for v in res["verts"]:
            v.co += Vector((0, 0, 0.08 * math.sin(v.co.x * 3.0) * math.cos(v.co.y * 2.0)))
    # timber shores under the high side
    for zi in range(4):
        s = -0.5 + 0.33 * zi
        hp = pt(s, 0.5, 1.0)
        gp = ROT0 @ hp + (ROT0 @ Vector((4.2, 0, 0)))
        gp.y = G - 0.2
        gbeam(P, TIM, hp, level(gp), 0.42, 0.42, up=(0, 0, 1))
        gbox(P, TIM, level(Vector((gp.x, G + 0.05, gp.z))), (1.2, 0.15, 0.8), IROT0)
    # the gangway: the builder's stair from the flats to the breach (its numbers), as cleated planks on two trestles
    br = ROT0 @ Vector((-sec(-0.4, 0.78)[0], yd(-0.4) - 0.1, -0.4 * HALF_LEN))
    out2 = ROT0 @ Vector((-1.0, 0, 0))
    out2.y = 0
    out2.normalize()
    foot = br + out2 * 9.0
    gh = G - 1.1
    lo = Vector((foot.x, gh + 0.1, foot.z))
    hi = br - out2 * 0.6
    steps = max(6, int(math.ceil((br.y - gh) / 0.36)))
    run = Vector((hi.x - lo.x, 0, hi.z - lo.z))
    d = run.normalized()
    side = d.cross(Vector((0, 1, 0))).normalized()
    tread = run.length / steps
    rise = (hi.y - lo.y) / steps
    Rl = IROT0 @ Matrix((side, Vector((0, 1, 0)), d)).transposed()
    for i in range(steps):
        top = lo.y + rise * (i + 1)
        c = lo + d * (tread * (i + 0.5))
        if top < G - 0.05:
            continue
        gbox(P, TIM, level(Vector((c.x, top - 0.06, c.z))), (2.2, 0.12, tread + 0.04), Rl, bevel=0.01)
    for sx in (-1, 1):
        a = lo + side * (sx * 1.1) + Vector((0, -0.1, 0))
        b = hi + side * (sx * 1.1) + Vector((0, -0.1, 0))
        gbeam(P, TIM, level(a), level(b), 0.1, 0.36, up=tuple(IROT0 @ Vector((0, 1, 0))))
        gbeam(P, ROPE, level(a + Vector((0, 1.1, 0))), level(b + Vector((0, 1.1, 0))), 0.05, 0.05)
        for t in (0.35, 0.7):
            p = a.lerp(b, t)
            gbeam(P, TIM, level(Vector((p.x, G - 0.2, p.z))), level(p + Vector((0, 1.2, 0))), 0.12, 0.12)
    # its collision (the kit's: a ramp through the treads), in the ship's frame
    Pg = L.Parts()
    stairs_col(Pg, lo, hi, 2.2)
    bm = Pg.of("col")
    for v in bm.verts:
        v.co = B(level(Vector((v.co.x, v.co.z, -v.co.y))))
    import bmesh
    me = bpy.data.meshes.new("tmp")
    bm.to_mesh(me)
    bm.free()
    bm2 = Pc.of("col")
    bm2.from_mesh(me)
    bpy.data.meshes.remove(me)
    # the anchor cable from the bow, out over the salt to the anchor
    bow = pt(1.0, 0.75, 1.0)
    bw = ROT0 @ bow
    ap = bw + (ROT0 @ Vector((0, 0, 1))) * 4.0
    ap.y = G + 0.4
    for k in range(14):
        t0, t1 = k / 14, (k + 1) / 14
        p0 = bw.lerp(ap, t0) - Vector((0, 0.7 * 4 * t0 * (1 - t0), 0))
        p1 = bw.lerp(ap, t1) - Vector((0, 0.7 * 4 * t1 * (1 - t1), 0))
        gtube(P, IRON, [level(p0), level(p1)], [0.07, 0.07], sides=6)
    shank_a, shank_b = Vector((ap.x, G + 0.2, ap.z)), Vector((ap.x, G + 2.4, ap.z))
    gtube(P, IRON, [level(shank_a), level(shank_b)], [0.14, 0.12], sides=8)
    gtube(P, IRON, [level(shank_a + Vector((-1.1, 0.5, 0))), level(shank_a + Vector((-0.6, 0.05, 0))), level(shank_a),
                    level(shank_a + Vector((0.6, 0.05, 0))), level(shank_a + Vector((1.1, 0.5, 0)))], [0.06, 0.12, 0.15, 0.12, 0.06], sides=8)
    gbeam(P, TIM, level(shank_b + Vector((-1.0, 0, 0))), level(shank_b + Vector((1.0, 0, 0))), 0.2, 0.2)


def main():
    L.reset()
    P, Pc, Pw = L.Parts(), L.Parts(), L.Parts()
    hull(P, Pc)
    deck(P, Pc, Pw)
    castle(P, Pc, Pw)
    masts(P, Pc, Pw)
    ground(P, Pc)
    L.roughen(P, TIM, 0.012, 1.5, seed=3.0)
    objs = L.finish(P, "Ship", smooth_keys=(ROPE, IRON, SALT))
    # the torn sails get a body (1 Dec: a single sheet showed its back, magenta on the audit sheet): 12 mm of cloth, both faces fronts
    import bmesh
    for o in objs:
        if o.name.endswith(CLOTH):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.012)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
            bm.to_mesh(o.data)
            bm.free()
            bm = None
    # the hull's tone: tar-black low, salt-crusted near the flats, sun- and salt-silvered high
    for o in objs:
        if o.name.endswith("w2s_timber"):
            col = o.data.color_attributes["Col"]
            # the planks' own tone jitter halved toward the timber's mean (ART-13: per plank it read as a checkerboard at 30 m)
            n = max(1, len(col.data))
            mean = [sum(d.color[k] for d in col.data) / n for k in range(3)]
            for d in col.data:
                c = list(d.color)
                d.color = [mean[k] + (c[k] - mean[k]) * 0.5 for k in range(3)] + [c[3]]
            for poly in o.data.polygons:
                for li in poly.loop_indices:
                    v = o.data.vertices[o.data.loops[li].vertex_index].co
                    g = ROT0 @ Vector((v.x, v.z, -v.y))
                    hgt = g.y - GROUND
                    c = list(col.data[li].color)
                    tar = max(0.0, 1.0 - hgt / 2.2) * 0.45
                    salt = max(0.0, 1.0 - max(hgt - 0.2, 0.0) / 1.4) * (0.75 + 0.25 * math.sin(v.x * 1.3 + v.y * 0.4)) * 0.55     # a crust from the flats up, fading
                    for k in range(3):
                        c[k] = min(1.0, c[k] * (1.0 - tar) * (1.0 - salt) + (0.66, 0.65, 0.62)[k] * salt)
                    col.data[li].color = c
    win = L.finish(Pw, "ShipWin", toned=False)
    L.vertex_ao(objs, samples=16, dist=2.0)
    col = L.colonly(Pc, "salt_ship")
    lods = L.lods(objs, ratios=(0.35, 0.1), min_tris=2000)
    total = L.export(objs + win + lods + [col], os.path.join(L.MODELS, "salt_ship.glb"), "salt_ship", fix=False)
    L.save_blend("salt_ship")
    print("GROUND %.3f LOW %.3f" % (GROUND, LOW))
    if REVIEW:
        L.review("salt_ship", REVIEW, [((34.0, 30.0, 12.0), (0, 0, 5.0), 26), ((-30.0, -24.0, 6.0), (0, 0, 5.0), 26),
                                      ((-10.0, 9.0, 4.0), (-4.0, 6.0, 4.5), 30), ((1.0, 16.0, 10.0), (0, 2.0, 8.0), 30),
                                      ((0.0, 34.0, 4.0), (0, 0, 7.0), 30)],
                 size=(1280, 720), samples=40, warm=[((0, 20.4, 9.5), 400.0), ((0, -0.4, 19.5), 120.0), ((0, -3.5, 3.6), 60.0)],
                 moon=1.1, ground=GROUND - 0.02)


if __name__ == "__main__":
    main()
