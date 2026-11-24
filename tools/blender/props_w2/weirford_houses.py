"""WEIRFORD'S HOUSES (wave 2): the inn (the Grey Heron), the smithy, two cottages, the stables and the watch hut, modelled as
real buildings to stand with the bridge, the mill and the palisade (r37_*.glb). Each is art/models/props_w2/weirford_<id>.glb,
in DESIGN metres about its foot: the game scales it by the scale pilot's factor (scale_pilot.gd ARCH "s") as the code-built
house was (realm_pois_west_marches.gd _house, now gone).

Every dimension the interiors, the people and the nav read is the old house's, to the centimetre: the walls' planes (t 0.34),
the floor's top (0.66), the door's opening (door_w x door_h, centred on the front), the steps (each riser under the nav's 0.32 m),
the hearth's breast and firebox on the back wall at x = 0.3 w (cottage_hearth.gd fire() lays its logs and light in it), the
windows (x = +-(door_w/2 + span 0.55), sill height by door_h), the chimney's stack. The collision (<id>-colonly) is those solids
only: plinth, floor, walls, steps, stack, hearth breast (the open buildings' posts), as the kit's solids were.

What is new is the building: a stone plinth with a chamfered course; walls of a dressed stone base course under lime-washed
plaster (daub) in a half-timbered oak frame (posts, sill beam, rail, wall plate, braces), or of weatherboard (the stables and
the watch hut); deep-set windows with oak frames, mullion and transom, leaded panes that glow (w2e_window: the room's light;
dark ones `lit` 0), shutters standing open, stone sills and lintels; a plank door with iron straps standing ajar; roofs with
real thickness and overhang: a deck on rafters whose tails show under the eaves, fascia and barge boards, and laid courses of
riven slate or split shingles (each slate a piece, each course lifted at its foot), ridge tiles; gable ends with a king post
and a small lit loft window; a chimney of coursed stone with a drip course, cap and pots (the smoke's point is the pot's top:
realm_pois_west_marches.gd CHIMNEY). Plaster lines the rooms; the floor is boarded.

Frame: Blender; the front faces -Y (Godot +Z), x across, the foot at the origin (the plinth's top course at 0.2, the floor at 0.66).

  tools/blender/run_guarded.sh blender -b -P tools/blender/props_w2/weirford_houses.py -- --id inn|smithy|cot_a|cot_b|stables|watch_hut [--review DIR]
"""
import bpy
import math
import os
import random
import zlib
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mathutils import Vector, Matrix
import w2_lib as L

ID = L.arg("--id", "cot_b")
REVIEW = L.arg("--review", "")
T = 0.34
FLOOR = 0.66
PITCH = math.radians(38.0)
# id -> size (w, d), h, door_h, door_w, roof, wall, glow, open (the BLD design merged with the scale pilot's ARCH)
HOUSES = {
    "inn": ((13.0, 9.0), 3.9, 3.2, 1.9, "slate", "brick", 4, False),
    "smithy": ((8.0, 6.0), 3.4, 2.4, 1.4, "slate", "brick", 1, True),
    "cot_a": ((6.5, 5.0), 3.1, 2.75, 1.5, "wood", "brick", 1, False),
    "cot_b": ((6.0, 5.0), 3.1, 2.75, 1.5, "wood", "brick", 1, False),
    "stables": ((12.0, 7.0), 3.4, 2.4, 1.4, "wood", "wood", 0, True),
    "watch_hut": ((5.0, 4.0), 3.0, 2.7, 1.5, "wood", "wood", 1, False),
}
STONE, ASH, DAUB, TIM, IRON, SLATE = "w2s_hewn", "w2s_ashlar", "w2s_daub", "w2s_timber", "w2s_iron", "w2s_slate"


def V(x, y, z):
    return Vector((x, y, z))


def bx(P, key, c, size, R=None, bevel=0.0):
    return L.box(P, key, c, size, R, bevel)


class House:
    def __init__(self, hid):
        (self.w, self.d), self.h, self.dh, self.dw, self.roof, self.wall, self.glow, self.open = HOUSES[hid]
        self.id = hid
        self.P = L.Parts()            # the building
        self.WL = L.Parts()           # lit window panes
        self.WD = L.Parts()           # dark window panes
        self.C = L.Parts()            # collision
        self.rng = random.Random(zlib.crc32(hid.encode()))          # (a str hash changes every run)
        self.run = self.d * 0.5 + 0.7
        self.rise = self.run * math.tan(PITCH)

    def solid(self, c, size, R=None):
        bx(self.C, "col", c, size, R)

    # --- plinth, floor, steps ------------------------------------------------------------------------------------
    def base(self):
        w, d = self.w, self.d
        bx(self.P, ASH, (0, 0, -0.5), (w + 0.7, d + 0.7, 1.4), bevel=0.03)
        self.solid((0, 0, -0.5), (w + 0.7, d + 0.7, 1.4))
        bx(self.P, STONE, (0, 0, 0.25), (w + 0.78, d + 0.78, 0.12), bevel=0.04)          # the chamfered top course
        bx(self.P, ASH, (0, 0, 0.6), (w + 0.3, d + 0.3, 0.12), bevel=0.02)
        self.solid((0, 0, 0.6), (w + 0.3, d + 0.3, 0.12))
        # the boarded floor inside
        n = int((w - 2 * T) / 0.22)
        for i in range(n):
            x = -w / 2 + T + 0.11 + i * (w - 2 * T) / n
            bx(self.P, TIM, (x, 0, FLOOR - 0.005), ((w - 2 * T) / n - 0.008, d - 2 * T, 0.03))
        if self.open:
            for i in range(3):
                c = (0, -(d / 2 + 0.325 + 0.45 * (2 - i)), 0.165 * (i + 1) - 0.4)
                bx(self.P, STONE, c, (w + 0.3, 0.45, 0.8), bevel=0.025)
                self.solid(c, (w + 0.3, 0.45, 0.8))
        else:
            dw = self.dw
            for c, s in (((0, -(d / 2 + 0.35), 0.33), (dw + 0.5, 0.7, 0.28)), ((0, -(d / 2 + 1.0), -0.06), (dw + 0.9, 0.6, 0.68)),
                         ((0, -(d / 2 + 1.6), -0.2), (dw + 1.3, 0.6, 0.68))):
                bx(self.P, STONE, c, s, bevel=0.025)
                self.solid(c, s)

    # --- walls -------------------------------------------------------------------------------------------------
    def windows(self):
        """[(x, z_centre, lit)] on the front wall, as the code laid them."""
        out = []
        if self.open:
            return out
        span = self.w * 0.5 - self.dw * 0.5 - 1.0
        if span > 0.9:
            xs = [-(self.dw * 0.5 + span * 0.55), self.dw * 0.5 + span * 0.55]
            for i, x in enumerate(xs):
                out.append((x, 1.9 + (self.dh - 2.4) * 0.4, i < self.glow or self.glow >= 2))
        return out

    def wall_run(self, a, b, z0, z1, outward, holes=()):
        """A wall between points a, b (xy at the wall's centre line), z0..z1, `outward` the exterior normal (xy).
        holes: [(u0, u1, z0, z1)] along the run (u from a) left open (door, windows). Builds the wall body around them in the
        right materials and the timber frame on its outer face."""
        a, b = Vector(a), Vector(b)
        L_ = (b - a).length
        u = (b - a) / L_
        n = Vector(outward)
        base_top = 1.45
        R = Matrix((u.to_3d(), n.to_3d(), Vector((0, 0, 1)))).transposed()

        def piece(u0, u1, za, zb, key, thick=T, out=0.0):
            if u1 - u0 < 0.01 or zb - za < 0.01:
                return
            c = a + u * ((u0 + u1) * 0.5) + n * out
            bx(self.P, key, (c.x, c.y, (za + zb) * 0.5), (u1 - u0, thick, zb - za), R)

        # cut the run into columns between holes
        cuts = sorted(holes)
        spans = []
        u0 = 0.0
        for h in cuts:
            spans.append((u0, h[0], None))
            spans.append((h[0], h[1], h))
            u0 = h[1]
        spans.append((u0, L_, None))
        upper = DAUB if self.wall == "brick" else TIM
        for (s0, s1, hole) in spans:
            if hole is None:
                piece(s0, s1, z0, base_top, ASH, T + 0.04, 0.02)
                piece(s0, s1, base_top, z1, upper, T - 0.02, -0.01)
            else:
                hz0, hz1 = hole[2], hole[3]
                if hz0 > z0 + 0.01:
                    piece(s0, s1, z0, min(hz0, base_top), ASH, T + 0.04, 0.02)
                    if hz0 > base_top:
                        piece(s0, s1, base_top, hz0, upper, T - 0.02, -0.01)
                if hz1 < z1:
                    piece(s0, s1, max(hz1, z0), z1, upper if hz1 >= base_top else ASH, T - 0.02, -0.01)
                # the reveal: the opening's sides lined with stone (deep-set)
                for uu in (s0, s1):
                    piece(uu - 0.04, uu + 0.04, hz0, hz1, STONE, T + 0.02, 0.0)
        # weatherboard walls: boards lapped over the upper wall
        if self.wall != "brick":
            nb = int((z1 - base_top) / 0.22)
            for i in range(nb):
                za = base_top + i * (z1 - base_top) / nb
                for (s0, s1, hole) in spans:
                    if hole is not None and za + 0.11 > hole[2] and za < hole[3]:
                        continue
                    c = a + u * ((s0 + s1) * 0.5) + n * (T * 0.5 + 0.015)
                    bx(self.P, TIM, (c.x, c.y, za + 0.12), (s1 - s0, 0.03, 0.25), R @ Matrix.Rotation(-0.08, 3, 'X'))
        # the oak frame on the outer face: sill beam, rail, wall plate, posts every ~1.6 m, braces
        fo = T * 0.5 + 0.03
        c = a + u * (L_ * 0.5) + n * fo
        bx(self.P, TIM, (c.x, c.y, z1 - 0.1), (L_ + 0.02, 0.1, 0.2), R, bevel=0.012)            # the wall plate
        for (s0, s1, hole) in spans:                                                          # the sill beam, broken at a door
            if hole is not None and hole[2] < base_top + 0.1:
                continue
            c = a + u * ((s0 + s1) * 0.5) + n * fo
            bx(self.P, TIM, (c.x, c.y, base_top + 0.06), (s1 - s0 + 0.02, 0.1, 0.14), R, bevel=0.012)
        posts = [0.0, L_]
        k = max(1, int(L_ / 1.7))
        for i in range(1, k):
            posts.append(L_ * i / k)
        for h in cuts:
            posts += [h[0] - 0.08, h[1] + 0.08]
        posts = sorted(set(round(p, 3) for p in posts))
        for p in posts:
            if any(h[0] - 0.02 < p < h[1] + 0.02 for h in cuts):
                continue
            c = a + u * p + n * fo
            bx(self.P, TIM, (c.x, c.y, (base_top + z1) * 0.5), (0.16, 0.1, z1 - base_top), R, bevel=0.012)
        rail_z = self.dh - 0.2 if not self.open else z1 - 1.0
        for i in range(len(posts) - 1):
            p0, p1 = posts[i], posts[i + 1]
            if p1 - p0 < 0.5 or any(not (p1 <= h[0] or p0 >= h[1]) for h in cuts):
                continue
            c = a + u * ((p0 + p1) * 0.5) + n * fo
            bx(self.P, TIM, (c.x, c.y, rail_z), (p1 - p0, 0.09, 0.13), R, bevel=0.01)
            if self.wall == "brick" and (i % 2 == 0):
                pa = a + u * (p0 + 0.08) + n * fo
                pb = a + u * (p1 - 0.08) + n * fo
                za, zb = (base_top + 0.1, rail_z - 0.05) if i % 4 == 0 else (rail_z - 0.05, base_top + 0.1)
                L.beam(self.P, TIM, (pa.x, pa.y, za), (pb.x, pb.y, zb), 0.12, 0.08, up=n.to_3d())

    def walls(self):
        w, d, h, t = self.w, self.d, self.h, T
        z0, z1 = FLOOR, h + 0.2
        hw, hd = w / 2 - t / 2, d / 2 - t / 2
        # back and sides (solid)
        # a window in the back wall too, left of the hearth's breast (its sill over the rooms' furniture): lit from behind
        back = [] if (self.open or w < 5.0) else [(w * 0.3 - 2.4, 1.9 + (self.dh - 2.4) * 0.4)]
        # (the back wall runs -x to +x but faces +y: a point at x is u = w/2 + x along it)
        self.wall_run((-w / 2, hd), (w / 2, hd), z0, z1, (0, 1), tuple((w / 2 + xb - 0.5, w / 2 + xb + 0.5, zc - 0.5, zc + 0.5) for xb, zc in back))
        for xb, zc in back:
            self.turned_window(0, zc, self.glow > 0, x=-xb, dist=d / 2, angle=math.pi)
        side = self.side_windows()
        sh = tuple((d / 2 - 0.5, d / 2 + 0.5, zc - 0.5, zc + 0.5) for zc in side)
        self.wall_run((-hw, -d / 2), (-hw, d / 2), z0, z1, (-1, 0), sh)
        self.wall_run((hw, d / 2), (hw, -d / 2), z0, z1, (1, 0), sh)
        for zc in side:
            for sx in (-1, 1):
                self.turned_window(sx, zc, self.glow > 0)
        self.solid((0, hd, (z0 + z1) / 2), (w, t, z1 - z0))
        self.solid((-hw, 0, (z0 + z1) / 2), (t, d, z1 - z0))
        self.solid((hw, 0, (z0 + z1) / 2), (t, d, z1 - z0))
        # the corner posts (the code's 0.3 m posts at the corners)
        for x in (-w / 2, w / 2):
            for y in (-d / 2, d / 2):
                bx(self.P, TIM, (x, y, h * 0.5 + 0.3), (0.3, 0.3, h + 0.2), bevel=0.02)
        if self.open:
            for sx in (-1, 1):
                c = (sx * (w / 2 - 0.2), -(d / 2 - 0.2), h * 0.5 + 0.5)
                bx(self.P, TIM, c, (0.36, 0.36, h), bevel=0.025)
                self.solid(c, (0.36, 0.36, h))
                L.beam(self.P, TIM, (sx * (w / 2 - 0.3), -(d / 2 - 0.2), h - 1.15), (sx * (w / 2 - 1.5), -(d / 2 - 0.2), h - 0.1), 0.16, 0.16)
            bx(self.P, TIM, (0, -(d / 2 - 0.2), h - 0.1), (w, 0.34, 0.34), bevel=0.02)
        else:
            holes = [((w / 2 - self.dw / 2) - 0.0, (w / 2 + self.dw / 2), FLOOR, self.dh)]
            for (x, zc, lit) in self.windows():
                holes.append((w / 2 + x - 0.5, w / 2 + x + 0.5, zc - 0.5, zc + 0.5))
            self.wall_run((-w / 2, -hd), (w / 2, -hd), z0, z1, (0, -1), holes)
            seg = (w - self.dw) * 0.5
            for sx in (-1, 1):
                self.solid((sx * (self.dw / 2 + seg / 2), -hd, (z0 + z1) / 2), (seg, t, z1 - z0))
            self.solid((0, -hd, self.dh + (h + 0.2 - self.dh) * 0.5 + 0.1), (self.dw + 0.3, t, h - self.dh + 0.2))
            self.door()
            for (x, zc, lit) in self.windows():
                self.window(x, -d / 2, zc, lit)
        self.lining()

    def door(self):
        dw, dh, d = self.dw, self.dh, self.d
        y = -d / 2
        for sx in (-1, 1):
            bx(self.P, TIM, (sx * (dw / 2 + 0.08), y - 0.03, (dh + FLOOR) / 2), (0.16, 0.14, dh - FLOOR), bevel=0.015)
        bx(self.P, TIM, (0, y - 0.03, dh), (dw + 0.4, 0.16, 0.18), bevel=0.015)
        bx(self.P, STONE, (0, y - 0.04, dh + 0.17), (dw + 0.7, 0.26, 0.16), bevel=0.02)
        bx(self.P, STONE, (0, y + 0.02, FLOOR + 0.02), (dw, T + 0.06, 0.06), bevel=0.01)      # the threshold
        # the leaf: planks with two iron straps, hung on the left jamb, standing ajar into the room
        hinge = V(-dw / 2, y + T, FLOOR + 0.02)
        R = Matrix.Rotation(1.05, 3, 'Z')
        n = 5
        for i in range(n):
            x = (i + 0.5) * dw / n
            c = hinge + R @ V(x, 0.04, (dh - FLOOR - 0.06) / 2)
            bx(self.P, TIM, c, (dw / n - 0.01, 0.06, dh - FLOOR - 0.08), R, bevel=0.006)
        for z in (0.35, dh - FLOOR - 0.45):
            c = hinge + R @ V(dw * 0.45, -0.005, z)
            bx(self.P, IRON, c, (dw * 0.86, 0.015, 0.06), R)

    def side_windows(self):
        """A window in the middle of each end wall of a closed house (above the furniture's height: the rooms' pieces stand
        under 1.1 m along those walls): the town's light reads from every side."""
        if self.open or self.d < 4.5:
            return []
        return [1.9 + (self.dh - 2.4) * 0.4]

    def turned_window(self, sx, zc, lit, x=0.0, dist=None, angle=None):
        """window() built facing the front, then turned onto the end wall at x = sx w/2 (centred on its depth)."""
        keep = (self.P, self.WL, self.WD)
        self.P, self.WL, self.WD = L.Parts(), L.Parts(), L.Parts()
        self.window(x, -(self.w / 2 if dist is None else dist), zc, lit)
        M = Matrix.Rotation(sx * math.pi * 0.5 if angle is None else angle, 4, 'Z')
        for dst, src in zip(keep, (self.P, self.WL, self.WD)):
            for key, bm in src.bm.items():
                for v in bm.verts:
                    v.co = M @ v.co
                me = bpy.data.meshes.new("tmpwin")
                bm.to_mesh(me)
                bm.free()
                dst.of(key).from_mesh(me)
                bpy.data.meshes.remove(me)
        self.P, self.WL, self.WD = keep

    def window(self, x, yface, zc, lit):
        y = yface
        bx(self.P, STONE, (x, y - 0.1, zc - 0.55), (1.3, 0.3, 0.12), bevel=0.02)       # sill
        bx(self.P, STONE, (x, y - 0.04, zc + 0.56), (1.3, 0.2, 0.14), bevel=0.02)      # lintel
        # oak frame, set back in the reveal, mullion and transom; the leaded panes behind
        depth = y + 0.12
        for sx in (-1, 1):
            bx(self.P, TIM, (x + sx * 0.46, depth, zc), (0.08, 0.1, 1.0), bevel=0.008)
        for sz in (-1, 1):
            bx(self.P, TIM, (x, depth, zc + sz * 0.46), (1.0, 0.1, 0.08), bevel=0.008)
        bx(self.P, TIM, (x, depth - 0.01, zc), (0.06, 0.1, 0.94), bevel=0.006)
        bx(self.P, TIM, (x, depth - 0.01, zc + 0.08), (0.94, 0.1, 0.06), bevel=0.006)
        # lead cames in a diamond lattice across the panes
        for k in range(-4, 5):
            for sgn in (-1, 1):
                a = V(x - 0.42, depth - 0.052, zc + k * 0.22 - 0.42 * sgn)
                b = V(x + 0.42, depth - 0.052, zc + k * 0.22 + 0.42 * sgn)
                # clip to the frame (a rough clip: keep the inside part)
                pts = []
                for t in [i / 60 for i in range(61)]:
                    p = a.lerp(b, t)
                    if abs(p.z - zc) < 0.43 and abs(p.x - x) < 0.43:
                        pts.append(p)
                if len(pts) >= 2:
                    L.beam(self.P, IRON, pts[0], pts[-1], 0.012, 0.008, up=Vector((0, -1, 0)))
        W = self.WL if lit else self.WD
        bx(W, "w2e_window", (x, depth + 0.03, zc), (0.9, 0.02, 0.9))
        # shutters standing open against the wall
        for sx in (-1, 1):
            hinge = V(x + sx * 0.5, y - 0.03, zc)
            R = Matrix.Rotation(sx * -1.35, 3, 'Z')
            for i in range(3):
                c = hinge + R @ V(sx * (0.08 + i * 0.155), 0, 0)
                bx(self.P, TIM, c, (0.15, 0.04, 1.0), R, bevel=0.006)
            bx(self.P, TIM, hinge + R @ V(sx * 0.24, -0.03, 0.25), (0.46, 0.03, 0.08), R)
            bx(self.P, TIM, hinge + R @ V(sx * 0.24, -0.03, -0.25), (0.46, 0.03, 0.08), R)

    def lining(self):
        """Plaster on the inside faces (cottage_hearth.gd surround's lining, now the building's own)."""
        w, d, h, t = self.w, self.d, self.h, T
        y0, wh = 0.9, h - 0.9
        e = 0.016
        zm = y0 + wh * 0.5
        bx(self.P, DAUB, (0, d / 2 - t - e, zm), (w - 2 * t, 0.03, wh))
        for sx in (-1, 1):
            bx(self.P, DAUB, (sx * (w / 2 - t - e), 0, zm), (0.03, d - 2 * t, wh))
        # a skirting of boards round the floor, and the ceiling's joists
        for sx in (-1, 1):
            bx(self.P, TIM, (sx * (w / 2 - t - 0.02), 0, FLOOR + 0.08), (0.03, d - 2 * t, 0.16))
        nj = int(w / 0.9)
        for i in range(nj):
            x = -w / 2 + t + (i + 0.5) * (w - 2 * t) / nj
            bx(self.P, TIM, (x, 0, h + 0.05), (0.14, d - 0.1, 0.2), bevel=0.01)

    # --- hearth and chimney --------------------------------------------------------------------------------------
    def hearth(self):
        """The breast on the back wall (cottage_hearth.gd surround(): its sizes), the firebox the fire() lays its logs in."""
        w, d, h, t = self.w, self.d, self.h, T
        cx = w * 0.3
        yb = d / 2 - t - 0.35
        top = h + 0.2
        hi = top - FLOOR
        OPEN_W, OPEN_H, PIER = 1.0, 0.95, 0.65
        px = OPEN_W / 2 + PIER / 2
        for sx in (-1, 1):
            c = (cx + sx * px, yb, FLOOR + OPEN_H / 2)
            bx(self.P, ASH, c, (PIER, 0.7, OPEN_H), bevel=0.015)
            self.solid(c, (PIER, 0.7, OPEN_H))
        c = (cx, yb, FLOOR + OPEN_H + (hi - OPEN_H) / 2)
        bx(self.P, ASH, c, (OPEN_W + 2 * PIER, 0.7, hi - OPEN_H), bevel=0.015)
        self.solid(c, (OPEN_W + 2 * PIER, 0.7, hi - OPEN_H))
        bx(self.P, STONE, (cx, yb - 0.4, FLOOR + OPEN_H + 0.05), (OPEN_W + 2 * PIER + 0.3, 0.2, 0.12), bevel=0.02)
        bx(self.P, TIM, (cx, yb - 0.5, FLOOR + 1.3), (OPEN_W + 2 * PIER + 0.5, 0.4, 0.09), bevel=0.012)       # the mantel
        bx(self.P, STONE, (cx, yb - 0.55, FLOOR + 0.045), (OPEN_W + 2 * PIER + 0.3, 1.1, 0.09), bevel=0.015)
        bx(self.P, IRON, (cx, d / 2 - t - 0.03, FLOOR + OPEN_H / 2), (OPEN_W, 0.05, OPEN_H))                  # soot-black back
        # things on the mantel: a pot, two candles' stubs
        L.cyl(self.P, IRON, (cx - 0.6, yb - 0.5, FLOOR + 1.345), (cx - 0.6, yb - 0.5, FLOOR + 1.5), 0.08, 0.1, seg=10)
        for dx in (0.4, 0.55):
            L.cyl(self.P, "w2s_wax", (cx + dx, yb - 0.5, FLOOR + 1.345), (cx + dx, yb - 0.5, FLOOR + 1.43), 0.025, 0.022, seg=7)

    def chimney(self):
        """(x, y, z of the pot's top): the stack on the back wall over the hearth (or the open forge's, mid-roof)."""
        w, d, h = self.w, self.d, self.h
        cx = w * 0.3
        cy = (d / 2 - T - 0.35) if not self.open else d * 0.18
        sy = 0.7 if not self.open else 1.1
        zc = h + self.rise * 0.6
        hh = self.rise * 1.5 + 1.4
        bx(self.P, ASH, (cx, cy, zc), (1.1, sy, hh), bevel=0.02)
        self.solid((cx, cy, zc), (1.1, sy, hh))
        top = zc + hh / 2
        bx(self.P, STONE, (cx, cy, h + self.rise * 0.9), (1.24, sy + 0.14, 0.1), bevel=0.02)       # the drip course
        bx(self.P, STONE, (cx, cy, h + self.rise * 1.35 + 0.6), (1.4, 1.4 if self.open else sy + 0.3, 0.2), bevel=0.03)
        for sx in (-0.25, 0.25):
            L.cyl(self.P, STONE, (cx + sx, cy, h + self.rise * 1.35 + 0.7), (cx + sx, cy, h + self.rise * 1.35 + 1.2), 0.15, 0.12, seg=10)
            L.cyl(self.P, IRON, (cx + sx, cy, h + self.rise * 1.35 + 1.19), (cx + sx, cy, h + self.rise * 1.35 + 1.21), 0.1, 0.1, seg=10)
        return (cx, cy, h + self.rise * 1.35 + 1.2)

    # --- roof --------------------------------------------------------------------------------------------------
    def roof_(self):
        w, d, h = self.w, self.d, self.h
        run, rise = self.run, self.rise
        slope = run / math.cos(PITCH)
        L_ = w + 1.2
        ridge_z = h + rise + 0.05
        for s in (-1, 1):
            # the slope frame: u along the ridge (x), v down the slope toward the eave, n up out of the roof
            v = Vector((0, s * math.cos(PITCH), -math.sin(PITCH)))
            n = Vector((0, s * math.sin(PITCH), math.cos(PITCH)))
            ridge = V(0, 0, ridge_z)
            R = Matrix((Vector((1, 0, 0)), v, n)).transposed()
            # the deck (0.2) and under it the rafters, their tails out under the eave
            c = ridge + v * (slope / 2) - n * 0.1
            bx(self.P, TIM, c, (L_, slope, 0.16), R)
            nr = int(L_ / 0.6)
            for i in range(nr + 1):
                x = -L_ / 2 + 0.1 + i * (L_ - 0.2) / nr
                a = ridge + Vector((x, 0, 0)) - n * 0.25
                b = ridge + Vector((x, 0, 0)) + v * (slope + 0.05) - n * 0.25
                L.beam(self.P, TIM, a, b, 0.1, 0.16, up=n)
            # fascia at the eave, barge boards up the gables
            e = ridge + v * slope
            bx(self.P, TIM, e - n * 0.08 + v * 0.03, (L_ + 0.1, 0.05, 0.3), R, bevel=0.01)
            for sx in (-1, 1):
                bx(self.P, TIM, ridge + Vector((sx * (L_ / 2 + 0.03), 0, 0)) + v * (slope / 2) - n * 0.02, (0.06, slope + 0.1, 0.32), R, bevel=0.01)
            # the courses: riven slates or split shingles, each a piece, each course lifted at its foot
            expo = 0.3 if self.roof == "slate" else 0.26
            key = SLATE if self.roof == "slate" else "w2s_timber"
            nc = int(slope / expo)
            for ci in range(nc):
                vv = slope - ci * expo                         # the course's foot, measured down from the ridge
                x = -L_ / 2
                while x < L_ / 2 - 0.02:
                    tw = self.rng.uniform(0.26, 0.42) if self.roof == "slate" else self.rng.uniform(0.14, 0.26)
                    tw = min(tw, L_ / 2 - x)
                    tl = expo * 2.1
                    foot = ridge + Vector((x + tw / 2, 0, 0)) + v * vv
                    lift = Matrix.Rotation(-0.06 - self.rng.uniform(0, 0.03), 3, 'X') if s > 0 else Matrix.Rotation(0.06 + self.rng.uniform(0, 0.03), 3, 'X')
                    Rt = R @ Matrix.Rotation(self.rng.uniform(-0.02, 0.02), 3, 'Z')
                    c = foot - v * (tl / 2) + n * 0.035
                    bx(self.P, key, c, (tw - 0.012, tl, 0.024 if self.roof == "slate" else 0.03), Rt @ lift if False else Rt)
                    x += tw
        # ridge tiles
        nt = int(L_ / 0.45)
        for i in range(nt):
            x = -L_ / 2 + (i + 0.5) * L_ / nt
            L.cyl(self.P, SLATE if self.roof == "slate" else STONE, (x - L_ / nt / 2 + 0.01, 0, ridge_z + 0.06),
                  (x + L_ / nt / 2 - 0.01, 0, ridge_z + 0.06), 0.13, 0.12, seg=8)
        return ridge_z

    def gables(self):
        """Triangular gable walls from the wall plate to the ridge on both ends, a king post and a lit loft window."""
        w, d, h = self.w, self.d, self.h
        z0 = h + 0.2
        top = h + self.rise - 0.15
        half = self.run - (self.rise + 0.05 - 0.2) / math.tan(PITCH) - 0.1
        half = d / 2
        for sx in (-1, 1):
            x = sx * (w / 2 - T / 2)
            bm = self.P.of(DAUB if self.wall == "brick" else "w2s_timber")
            # a prism: triangle (y -half..half, z0..top) extruded T along x
            eave = top - half * math.tan(PITCH)             # the roof's underside over the wall line
            xi = x - T / 2 + 0.01
            pts = [V(xi, -half, z0), V(xi, half, z0), V(xi, half, eave), V(xi, 0, top), V(xi, -half, eave)]
            vs0 = [bm.verts.new(p) for p in pts]
            vs1 = [bm.verts.new(p + Vector((T - 0.02, 0, 0))) for p in pts]
            bm.faces.new(vs0[::-1])
            bm.faces.new(vs1)
            for i in range(5):
                j = (i + 1) % 5
                bm.faces.new((vs0[i], vs0[j], vs1[j], vs1[i]))
            fo = sx * (w / 2 + 0.03)
            bx(self.P, TIM, (fo, 0, (z0 + top) / 2), (0.1, 0.16, top - z0), bevel=0.012)            # king post
            L.beam(self.P, TIM, (fo, -half * 0.9, z0 + 0.1), (fo, -0.1, top - 0.3), 0.1, 0.12)
            L.beam(self.P, TIM, (fo, half * 0.9, z0 + 0.1), (fo, 0.1, top - 0.3), 0.1, 0.12)
            bx(self.P, TIM, (fo, 0, z0 + 0.9), (0.1, d * 0.62, 0.12), bevel=0.01)                     # collar
            # the loft window (lit when the house is), small, under the collar beside the king post
            if not self.open:
                wz = z0 + 0.45
                for yy in (-0.55,):
                    W = self.WL if self.glow > 0 else self.WD
                    gx = sx * (w / 2 + 0.002)
                    bx(W, "w2e_window", (gx, yy, wz), (0.02, 0.42, 0.5))
                    for dy in (-0.24, 0.24):
                        bx(self.P, TIM, (gx + sx * 0.03, yy + dy, wz), (0.07, 0.07, 0.6), bevel=0.006)
                    for dz in (-0.28, 0.28):
                        bx(self.P, TIM, (gx + sx * 0.03, yy, wz + dz), (0.07, 0.55, 0.07), bevel=0.006)
                    bx(self.P, TIM, (gx + sx * 0.025, yy, wz), (0.03, 0.035, 0.5))
                    bx(self.P, TIM, (gx + sx * 0.025, yy, wz), (0.03, 0.42, 0.035))

    def build(self):
        self.base()
        self.walls()
        if not self.open:
            self.hearth()
        chim = self.chimney()
        self.gables()
        self.roof_()
        L.roughen(self.P, ASH, 0.006, 3.0, seed=1.0)
        L.roughen(self.P, STONE, 0.006, 3.0, seed=2.0)
        return chim


def main():
    L.reset()
    H = House(ID)
    chim = H.build()
    name = "weirford_" + ID
    objs = L.finish(H.P, ID)
    lit = L.finish(H.WL, ID + "_WinLit", toned=False)
    dark = L.finish(H.WD, ID + "_WinDark", toned=False)
    L.vertex_ao(objs, samples=24, dist=1.4)
    col = L.colonly(H.C, ID)
    lods = L.lods(objs, ratios=(0.35, 0.1), min_tris=1500)
    L.export(objs + lit + dark + lods + [col], os.path.join(L.MODELS, name + ".glb"), name, fix=False)
    print("CHIMNEY %s %.3f %.3f %.3f (Godot: x, y, z = %.3f, %.3f, %.3f)" % (ID, chim[0], chim[1], chim[2], chim[0], chim[2], -chim[1]))
    L.save_blend(name)
    if REVIEW:
        w, d = H.w, H.d
        win = [((x, -d / 2 + 0.6, zc), 18.0) for (x, zc, lt) in H.windows() if lt]
        win += [((H.w * 0.3, d / 2 - 1.2, 1.4), 40.0)] if not H.open else [((0, 0, 1.6), 30.0)]
        L.review(name, REVIEW, [((w * 0.9, -d * 2.2, 3.5), (0, 0, 2.6), 30), ((-w * 1.1, -d * 1.4, 1.8), (0, 0, 3.0), 32),
                                ((w * 0.3, d * 2.4, 6.0), (0, 0, 2.4), 30), ((1.2, -d / 2 - 3.2, 1.8), (0.4, -d / 2, 2.0), 35)],
                 size=(1280, 720), samples=40, warm=win, moon=1.0, ground=-0.05)


if __name__ == "__main__":
    main()
