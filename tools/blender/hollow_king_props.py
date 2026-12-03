"""The Hollow King's built props (core/world/realm/wonders/r39/hollow_king.gd), modelled in the r37 prop pipeline of lore_props.py /
props_stones.py (parts `<Name>__<set>`: timber / slate / iron / lampglass; the macro tone in the vertex colour; no coplanar faces):

  art/models/props/hk_house.glb          a root house: planked walls on a plank floor, the door gap under its lintel, window frames, a
                                         pitched slate roof with a ridge beam and gable plates. Game frame: x across, door on +z (out)
  art/models/props/hk_flight_r / _l.glb  one flight of the stair: three steps, 4.6 m run along -y (Godot +z), 1.08 rise, with the rail,
                                         its balusters and the end post on the +x / -x side. Origin at the flight's foot (the kit's lo)
  art/models/props/hk_landing.glb        the 2.6 m square landing, top at the origin
  art/models/props/hk_deck.glb           one board of the deck's 12-gon ring (5.6 x 3.4) with its rim rail and posts, centred
  art/models/props/hk_cresset.glb        the deck's iron fire basin (1.8 m, 0.7 high)
  art/models/props/hk_lantern.glb        a lantern: lit glass (0.3 x 0.4 x 0.3) in an iron cage, centred (scaled per place)
  art/models/props/hk_wire.glb           the wire a crown lantern hangs by (2.2 m down from the origin, a ring at the limb)

  tools/blender/run.sh hollow_king_props.py -- [--only a,b] [--preview DIR] [--export]
"""
import math
import os
import sys

import bpy
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lore_props as LP                      # noqa: E402  (Mk, pillow, sweep, beam, put, finish, preview, export helpers)
import props_stones as ps                    # noqa: E402

if "slate" not in ps.SETS:
    ps.SETS.append("slate")
ps.TILE["slate"] = 1.2
Mk, pillow, sweep, beam, put = LP.Mk, LP.pillow, LP.sweep, LP.beam, LP.put
V = Vector


def plank_wall(mk, c, size, n, seed, st="timber", rot=0.0):
    """A wall of n horizontal planks: c = centre, size = (length x, thickness y, height z), the planks worn and a hair uneven."""
    r = __import__("random").Random(seed)
    L, T, H = size
    hh = H / n
    for i in range(n):
        z = c.z - H / 2 + hh * (i + 0.5)
        pillow(mk, V((c.x + r.uniform(-0.02, 0.02), c.y + r.uniform(-0.012, 0.012), z)), (L, T, hh * 0.97), rot, r.randrange(999), 0.025, 0.006, st, chip=0.01, lite=True)


def house():
    mk = Mk(900, "timber")
    hw, hd, wh = 2.5, 2.1, 2.7
    z0 = 0.15
    pillow(mk, V((0, 0, -0.05)), (hw * 2 + 0.6, hd * 2 + 0.6, 0.4), 0.0, 901, 0.04, 0.01, "timber", lite=False)
    plank_wall(mk, V((0, hd, z0 + wh / 2)), (hw * 2, 0.3, wh), 6, 902)                         # the back wall (toward the trunk)
    for s in (-1.0, 1.0):
        plank_wall(mk, V((s * hw, 0, z0 + wh / 2)), (0.3, hd * 2, wh), 6, 903 + int(s))
        rot = math.pi / 2
    for s in (-1.0, 1.0):                                                                    # the front wall either side of the door
        plank_wall(mk, V((s * (hw * 0.5 + 0.45), -hd, z0 + wh / 2)), (hw - 0.9, 0.3, wh), 6, 906 + int(s))
    pillow(mk, V((0, -hd, wh + 0.05)), (1.8, 0.35, 0.6), 0.0, 909, 0.03, 0.006, "timber")   # the lintel
    # the chinking behind the logs (1 Dec, the model eye review: dark holes through the walls at every log-end notch)
    pillow(mk, V((0, hd, z0 + wh / 2)), (hw * 2 - 0.05, 0.16, wh - 0.02), 0.0, 896, 0.005, 0.002, "timber", lite=False)
    for s in (-1.0, 1.0):
        pillow(mk, V((s * hw, 0, z0 + wh / 2)), (0.16, hd * 2 - 0.05, wh - 0.02), 0.0, 897, 0.005, 0.002, "timber", lite=False)
        pillow(mk, V((s * (hw * 0.5 + 0.45), -hd, z0 + wh / 2)), (hw - 0.9, 0.16, wh - 0.02), 0.0, 898, 0.005, 0.002, "timber", lite=False)
    for s in (-1.0, 1.0):                                                                    # door jambs, and a post at each corner
        beam(mk, (s * 0.92, -hd - 0.02, z0), (s * 0.92, -hd - 0.02, z0 + wh), 0.08, 0.08, "timber", 910 + int(s))
        for t in (-1.0, 1.0):
            beam(mk, (s * (hw + 0.05), t * (hd + 0.05), z0 - 0.1), (s * (hw + 0.05), t * (hd + 0.05), z0 + wh + 0.2), 0.11, 0.11, "timber", 914 + int(s + t * 2))
        # window frame on the side wall (the kit's lit pane stays): 1.0 x 1.0 from 1.1 up
        x = s * (hw + 0.2)
        for a, b_, w_, h_ in (((x, 0, 1.1 - 0.05), None, 1.1, 0.08), ((x, 0, 2.1 + 0.05), None, 1.1, 0.08)):
            pillow(mk, V(a), (0.07, w_, h_), 0.0, 920, 0.012, 0.002, "timber", lite=True)
        for yy in (-0.55, 0.55):
            pillow(mk, V((x, yy, 1.6)), (0.07, 0.08, 1.1), 0.0, 921, 0.012, 0.002, "timber", lite=True)
    # the pitched roof: courses of slate overlapping down each slope, a ridge beam, gable plates
    ridge_z = wh + 1.4
    eave_z = wh + 0.35
    ex = hw + 0.55
    slope = math.atan2(ridge_z - eave_z, ex)
    ln = math.hypot(ex, ridge_z - eave_z)
    for s in (-1.0, 1.0):
        for k in range(5):
            f = (k + 0.5) / 5
            cx_ = s * (ex * (1 - f))
            cz_ = eave_z + (ridge_z - eave_z) * f
            vs = pillow(mk, V((0, 0, 0)), (ln / 5 * 1.4, hd * 2 + 0.8, 0.1), 0.0, 930 + k, 0.02, 0.006, "slate", lite=False)   # closed: seen from inside (1 Dec)
            # (2 Dec: each course 15 mm proud of the one below: the courses' faces were coplanar where they overlap and the
            # flicker pass dropped them, leaving open slivers)
            put(mk, vs, Matrix.Translation(V((cx_, 0, cz_ + 0.05)) + V((s * math.sin(slope), 0, math.cos(slope))) * (0.015 * k)) @ Matrix.Rotation(s * slope, 4, 'Y'))
    beam(mk, (0, -hd - 0.4, ridge_z + 0.12), (0, hd + 0.4, ridge_z + 0.12), 0.3, 0.3, "timber", 940, None, 6, 0.55)
    for yy in (-hd, hd):
        d = 0.07 if yy > 0 else -0.07
        # (down onto the top log, 1 Dec: a slot under it; 2 Dec: up under the slates at the eaves too, a wedge of sky showed
        # between the gable's raked edge and the roof: a five-sided plate whose raked edges follow the slates' underside)
        def under(x_):
            return eave_z + (ridge_z - eave_z) * (1.0 - abs(x_) / ex) + 0.02 + 0.06 * (1.0 - abs(x_) / ex)
        gx = hw + 0.15
        tri = [(-gx, z0 + wh - 0.08), (gx, z0 + wh - 0.08), (gx, under(gx)), (0.0, ridge_z - 0.02), (-gx, under(gx))]
        rings = [[V((x_, yy - d, z_)) for x_, z_ in tri], [V((x_, yy + d, z_)) for x_, z_ in tri]]
        mk.cur = "timber"
        mk.loft(rings if yy < 0 else list(reversed(rings)), top=True, bot=True, hull=False)
        # barge boards up each rake, just outside the gable under the slates' overhang (they close the joint the stepped
        # courses leave over the gable's straight edge)
        for s in (-1.0, 1.0):
            vs = pillow(mk, V((0, 0, 0)), (ln, 0.07, 0.28), 0.0, 945 + int(s) + (2 if yy > 0 else 0), 0.015, 0.003, "timber", lite=False)
            zc = (eave_z + ridge_z) / 2 - 0.1
            put(mk, vs, Matrix.Translation(V((s * ex / 2, yy + (0.11 if yy > 0 else -0.11), zc))) @ Matrix.Rotation(s * slope, 4, 'Y'))
    return mk, 1.0


def flight(side):
    """A flight: six steps down the run (-y), foot at the origin (the kit's lo), rail on x = side * 1.25.
    (1 Dec, the model eye review: three 0.36 m box steps with a stringer slab through them did not read as a stair. Now six 0.18
    risers on a solid carriage with a sloped soffit (the flights spiral up the trunk: their undersides are seen), nosed treads,
    riser boards, close strings on both sides above the nosing line; the kit's ramp is still the walk.)"""
    mk = Mk(950 + (1 if side > 0 else 0), "timber")
    L = 4.6
    n = 6
    rise = 1.08 / n
    tread = L / n
    pitch = 1.08 / L

    def line(y):                                                                       # the nosings' line
        return rise + pitch * (-y)

    for i in range(n):
        top = rise * (i + 1)
        y0, y1 = -tread * i, -tread * (i + 1)
        zs0, zs1 = line(y0) - 0.34, line(y1) - 0.34
        mk.cur = "timber"
        rings = [[V((x_, y0, top - 0.05)), V((x_, y1, top - 0.05)), V((x_, y1, zs1)), V((x_, y0, zs0))] for x_ in (-1.17, 1.17)]
        mk.loft(rings, top=True, bot=True, hull=False)                                  # the carriage under this step
        pillow(mk, V((0, (y0 + y1) / 2 + 0.02, top - 0.03)), (2.34, tread + 0.05, 0.06), 0.0, 960 + i, 0.012, 0.003, "timber", chip=0.008)
        pillow(mk, V((0, y0 - 0.015, top - rise / 2 - 0.03)), (2.3, 0.035, rise - 0.06), 0.0, 952 + i, 0.006, 0.002, "timber", lite=False)   # (closed, 2 Dec)
    for s_ in (-1.0, 1.0):                                                               # the close strings, above the nosing line
        beam(mk, (s_ * 1.215, 0.3, line(0.3) - 0.13), (s_ * 1.215, -L + 0.45, line(-L + 0.45) - 0.13), 0.07, 0.42, "timber", 970, None, 6, 0.55,
             ref=V((1, 0, 0)))
    x = side * 1.25
    beam(mk, (x, 0.0, 1.0), (x, -L, 1.0 + 1.08), 0.11, 0.11, "timber", 971, None, 6, 0.55, ref=V((1, 0, 0)))          # the handrail
    beam(mk, (x, 0.0, 0.5), (x, -L, 0.5 + 1.08), 0.06, 0.06, "timber", 972, None, 6, 0.6, ref=V((1, 0, 0)))           # the knee rail
    for q in (0.0, 1 / 3, 2 / 3, 1.0):
        beam(mk, (x, -L * q, 0.05 + 1.08 * q), (x, -L * q, 1.0 + 1.08 * q + (0.1 if q == 1.0 else 0.0)), 0.09 if q in (0.0, 1.0) else 0.06, 0.09 if q in (0.0, 1.0) else 0.06, "timber", 973 + int(q * 3), None, 6, 0.6)
    return mk, 1.0


def landing():
    mk = Mk(980, "timber")
    for i in range(5):
        pillow(mk, V((-1.04 + 0.52 * i, 0, -0.16)), (0.5, 2.6, 0.32), 0.0, 981 + i, 0.03, 0.006, "timber", chip=0.01, lite=False)   # (closed, 1 Dec: hollow underneath)
    for s in (-1.0, 1.0):
        beam(mk, (s * 1.0, -1.25, -0.4), (s * 1.0, 1.25, -0.4), 0.14, 0.12, "timber", 990, None, 6, 0.6)
    return mk, 1.0


def deck():
    mk = Mk(1000, "timber")
    for i in range(5):
        pillow(mk, V((0, -1.36 + 0.68 * i, 0)), (5.6, 0.66, 0.3), 0.0, 1001 + i, 0.03, 0.006, "timber", chip=0.01, lite=False)   # (closed, 1 Dec)
    for s in (-1.8, 1.8):
        beam(mk, (s, -1.7, -0.3), (s, 1.7, -0.3), 0.2, 0.2, "timber", 1010, None, 6, 0.6)
    beam(mk, (-1.5, 1.8, 0.65), (1.5, 1.8, 0.65), 0.14, 0.14, "timber", 1011, None, 6, 0.55)
    for x in (-1.4, 0.0, 1.4):
        beam(mk, (x, 1.8, -0.1), (x, 1.8, 0.7), 0.16 if x == 0.0 else 0.1, 0.16 if x == 0.0 else 0.1, "timber", 1012 + int(x * 3), None, 6, 0.6)
    return mk, 1.0


def cresset():
    mk = Mk(1020, "iron")
    rings = [LP.ring_poly(12, rx, rx, z, 0, 0, 0.0, 0.9) for z, rx in ((0.0, 0.5), (0.18, 0.7), (0.45, 0.9), (0.6, 0.96), (0.66, 0.84), (0.6, 0.8))]
    mk.cur = "iron"
    mk.loft(rings[:5], top=False, bot=True, hull=False)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        beam(mk, (math.cos(a) * 0.55, math.sin(a) * 0.55, 0.0), (math.cos(a) * 0.9, math.sin(a) * 0.9, 0.62), 0.09, 0.09, "iron", 1021 + k, None, 6, 0.6)
    sweep(mk, [V((0, 0, 0.6 + 0.0)), V((0, 0, 0.62))], [(0.84, 0.84)] * 2, 12, 0.9, "iron", LP.TAG_IRONBAND, True, True)
    return mk, 1.0


def lantern():
    mk = Mk(1030, "iron")
    gw, gh = 0.15, 0.2
    for dx in (-1, 1):
        for dy in (-1, 1):
            beam(mk, (dx * gw, dy * gw, -gh), (dx * gw, dy * gw, gh), 0.025, 0.025, "iron", 1031, None, 4, 0.9)
    pillow(mk, V((0, 0, gh + 0.03)), (0.4, 0.4, 0.05), 0.0, 1035, 0.01, 0.002, "iron", lite=True)
    pillow(mk, V((0, 0, gh + 0.09)), (0.17, 0.17, 0.06), 0.0, 1036, 0.01, 0.002, "iron", lite=True)
    pillow(mk, V((0, 0, -gh - 0.02)), (0.36, 0.36, 0.04), 0.0, 1037, 0.01, 0.002, "iron", lite=True)
    beam(mk, (0, 0, gh + 0.12), (0, 0, gh + 0.5), 0.03, 0.03, "iron", 1038, None, 4, 0.9)               # the hanger
    glass = [LP.ring_poly(8, rad, rad, z, 0, 0, math.pi / 8, 1.0) for z, rad in ((-gh, 0.12), (-0.06, 0.17), (0.08, 0.17), (gh, 0.12))]
    mk.cur = "lampglass"
    mk.loft(glass, top=True, bot=True, hull=False)
    return mk, 1.0


def wire():
    mk = Mk(1040, "iron")
    sweep(mk, [V((0, 0, 0.0)), V((0, 0, -1.1)), V((0, 0, -2.2 + 0.18))], [(0.014, 0.014)] * 3, 4, 0.9, "iron", 0, True, True)
    for k, z in enumerate((0.0, -2.2 + 0.18)):
        sweep(mk, [V((0.0, 0, z + 0.06)), V((0.0, 0, z - 0.06))], [(0.055, 0.055)] * 2, 8, 1.0, "iron", LP.TAG_IRONBAND, True, True)
    return mk, 1.0


for _n, _f in (("hk_house", house), ("hk_flight_r", lambda: flight(1.0)), ("hk_flight_l", lambda: flight(-1.0)), ("hk_landing", landing), ("hk_deck", deck),
               ("hk_cresset", cresset), ("hk_lantern", lantern), ("hk_wire", wire)):
    LP.reg(_n, _f)

if __name__ == "__main__":
    names = [n for n in LP.REG if n.startswith("hk_")]
    for nm in (LP.ONLY or names):
        ps.reset()
        b = LP.build(nm)
        meshes = b["objs"]
        print("TRIS %-14s %5d  parts %s" % (nm, ps.tri_total(meshes), [o.name for o in meshes]))
        if LP.DO_EXPORT:
            ps.export(meshes + b["empties"], os.path.join(ps.PROPS, nm + ".glb"))
        if LP.PREVIEW:
            pts = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
            LP.preview(nm, meshes, sum(pts, Vector()) / len(pts))
