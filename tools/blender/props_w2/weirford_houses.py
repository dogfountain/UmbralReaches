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
import bmesh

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
        # the upper course runs down onto the chamfered one (1 Dec, the model eye review: a 12 cm slab at 0.54-0.66 left a strip of
        # open air under the walls all round every house)
        bx(self.P, ASH, (0, 0, 0.485), (w + 0.3, d + 0.3, 0.35), bevel=0.02)
        self.solid((0, 0, 0.485), (w + 0.3, d + 0.3, 0.35))
        # the boarded floor inside
        n = int((w - 2 * T) / 0.22)
        for i in range(n):
            x = -w / 2 + T + 0.11 + i * (w - 2 * T) / n
            bx(self.P, TIM, (x, 0, FLOOR - 0.005), ((w - 2 * T) / n - 0.008, d - 2 * T, 0.03))
        # the steps: each a solid block from inside the plinth out to its nose and down into the ground (2 Dec, the model eye
        # review: the lower steps were loose cubes beside the house, a hand's height of air under the top one), the lower ones
        # a little wider so no two blocks share a face. Treads (top, nose) as the nav knew them.
        if self.open:
            steps = [(w + 0.3 + 0.04 * (2 - i), 0.165 * (i + 1), d / 2 + 0.55 + 0.45 * (2 - i)) for i in range(3)]
        else:
            dw = self.dw
            steps = [(dw + 0.5, 0.47, d / 2 + 0.7), (dw + 0.9, 0.28, d / 2 + 1.3), (dw + 1.3, 0.14, d / 2 + 1.9)]
        for sw, top, nose in steps:
            back = d / 2 + 0.2
            c = (0, -(back + nose) * 0.5, (top - 0.6) * 0.5)
            s = (sw, nose - back, top + 0.6)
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
        bh = tuple((w / 2 + xb - 0.5, w / 2 + xb + 0.5, zc - 0.5, zc + 0.5) for xb, zc in back)
        bh += tuple((w / 2 + x - 0.35, w / 2 + x + 0.35, zc - 0.25, zc + 0.25) for x, zc in self.bays())
        self.wall_run((-w / 2, hd), (w / 2, hd), z0, z1, (0, 1), bh)
        for xb, zc in back:
            self.turned_window(0, zc, self.glow > 0, x=-xb, dist=d / 2, angle=math.pi)
        side = self.side_windows()
        sh = tuple((d / 2 - 0.5, d / 2 + 0.5, zc - 0.5, zc + 0.5) for zc in side)
        if self.id == "smithy":                                   # the forge's draught: a louvred vent high in each end wall
            sh = ((d / 2 - 0.55, d / 2 + 0.55, 2.55, 3.05),)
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
            self.front_open()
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

    def front_openings(self):
        """[(x0, x1, z0, z1, kind)] in the open buildings' front wall: the smithy's wide doorway (its leaves folded back), the
        stables' cart entrance between two stable doors, each a half-door, its upper leaf hooked back (2 Dec, the eye review:
        a cottage shell, no forge and no stalls read from the street)."""
        if self.id == "smithy":
            return [(-1.8, 1.8, FLOOR, 2.75, "wide")]
        return [(-2.5, 2.5, FLOOR, 2.9, "wide")] + [(sx * 4.6 - 0.65, sx * 4.6 + 0.65, FLOOR, 2.86, "half") for sx in (-1, 1)]

    def front_open(self):
        w, d, h = self.w, self.d, self.h
        hd = d / 2 - T / 2
        z0, z1 = FLOOR, h + 0.2
        ops = self.front_openings()
        self.wall_run((-w / 2, -hd), (w / 2, -hd), z0, z1, (0, -1), [(w / 2 + a, w / 2 + b, za, zb) for a, b, za, zb, _ in ops])
        # collision: the wall between the openings, the band over each, a half-door's shut lower leaf
        xs = sorted(ops)
        edges = [-w / 2] + [v for o in xs for v in (o[0], o[1])] + [w / 2]
        for i in range(0, len(edges), 2):
            a, b = edges[i], edges[i + 1]
            if b - a > 0.01:
                self.solid(((a + b) / 2, -hd, (z0 + z1) / 2), (b - a, T, z1 - z0))
        y = -d / 2
        for a, b, za, zb, kind in ops:
            cx, ow = (a + b) / 2, b - a
            self.solid((cx, -hd, (zb + z1) / 2), (ow, T, z1 - zb))
            # oak door posts set in the reveal, a lintel over (dropped 2 cm into the opening), the threshold stone
            pw = 0.22 if kind == "wide" else 0.14
            for sx in (-1, 1):
                bx(self.P, TIM, (cx + sx * (ow / 2 - pw / 2 + 0.03), -hd, (za + zb) / 2), (pw, T + 0.06, zb - za), bevel=0.015)
            bx(self.P, TIM, (cx, -hd, zb + 0.1), (ow + 0.5, T + 0.08, 0.24), bevel=0.02)
            bx(self.P, STONE, (cx, -hd + 0.02, FLOOR + 0.015), (ow - 0.02, T + 0.1, 0.05), bevel=0.01)
            if kind == "wide":
                # knee braces from the posts up to the lintel
                for sx in (-1, 1):
                    px = cx + sx * (ow / 2 - pw / 2 + 0.03)
                    L.beam(self.P, TIM, (px, y - 0.06, zb - 0.55), (px - sx * 0.55, y - 0.06, zb - 0.02), 0.12, 0.1)
                if self.id == "smithy":
                    # the two ledged and braced leaves, folded back flat against the wall outside, hung on strap hinges
                    for sx in (-1, 1):
                        x0 = cx + sx * (ow / 2 + 0.04)
                        lw, lh = 1.74, zb - za - 0.08
                        yl = y - 0.155
                        nb = 7
                        for k in range(nb):
                            bx(self.P, TIM, (x0 + sx * (k + 0.5) * lw / nb, yl, za + 0.04 + lh / 2), (lw / nb, 0.05, lh), bevel=0.006)
                        for zz in (0.35, lh / 2, lh - 0.35):
                            bx(self.P, TIM, (x0 + sx * lw / 2, yl + 0.045, za + 0.04 + zz), (lw - 0.08, 0.04, 0.16), bevel=0.008)
                            bx(self.P, IRON, (x0 + sx * 0.4, yl - 0.03, za + 0.04 + zz), (0.8, 0.012, 0.06))
                            bx(self.P, IRON, (x0, y - 0.09, za + 0.04 + zz), (0.07, 0.18, 0.07))          # the pintle
                        L.beam(self.P, TIM, (x0 + sx * 0.1, yl + 0.045, za + 0.43), (x0 + sx * (lw - 0.1), yl + 0.045, za + 0.04 + lh / 2 - 0.1), 0.12, 0.04,
                               up=Vector((0, -1, 0)))
                        L.beam(self.P, TIM, (x0 + sx * 0.1, yl + 0.045, za + 0.04 + lh / 2 + 0.1), (x0 + sx * (lw - 0.1), yl + 0.045, za + lh - 0.35),
                               0.12, 0.04, up=Vector((0, -1, 0)))
            else:
                # the half-door: the lower leaf shut in the frame (ledged, braced, a bolt), the upper hooked back on the wall
                iw = ow - 2 * (pw - 0.03)
                lh = 1.3
                nb = 6
                for k in range(nb):
                    bx(self.P, TIM, (cx - iw / 2 + (k + 0.5) * iw / nb, -hd, za + lh / 2), (iw / nb, 0.06, lh), bevel=0.006)
                for zz in (0.25, lh - 0.2):
                    bx(self.P, TIM, (cx, -hd - 0.05, za + zz), (iw - 0.06, 0.04, 0.15), bevel=0.008)
                L.beam(self.P, TIM, (cx - iw / 2 + 0.1, -hd - 0.05, za + 0.3), (cx + iw / 2 - 0.1, -hd - 0.05, za + lh - 0.25), 0.12, 0.04,
                       up=Vector((0, -1, 0)))
                bx(self.P, TIM, (cx, -hd - 0.03, za + lh + 0.03), (iw + 0.04, 0.12, 0.06), bevel=0.01)        # the leaf's cap rail
                bx(self.P, IRON, (cx + iw / 2 - 0.2, -hd - 0.08, za + lh - 0.4), (0.22, 0.02, 0.04))          # the bolt
                self.solid((cx, -hd, za + lh / 2), (ow, T, lh))
                sx = 1 if cx < 0 else -1                                                    # hinged on the side toward the entrance
                hx = cx + sx * (ow / 2)
                ul = zb - za - lh - 0.1
                yl = y - 0.155
                for k in range(nb):
                    bx(self.P, TIM, (hx + sx * (k + 0.5) * iw / nb, yl, za + lh + 0.06 + ul / 2), (iw / nb, 0.05, ul), bevel=0.006)
                for zz in (0.18, ul - 0.18):
                    bx(self.P, TIM, (hx + sx * iw / 2, yl + 0.045, za + lh + 0.06 + zz), (iw - 0.06, 0.04, 0.14), bevel=0.008)
                    bx(self.P, IRON, (hx + sx * 0.3, yl - 0.03, za + lh + 0.06 + zz), (0.6, 0.012, 0.05))
                    bx(self.P, IRON, (hx, y - 0.09, za + lh + 0.06 + zz), (0.07, 0.18, 0.07))
                L.cyl(self.P, IRON, (hx + sx * (iw + 0.02), yl, za + lh + 0.06 + ul / 2), (hx + sx * (iw + 0.02), y - 0.05, za + lh + 0.06 + ul / 2),
                      0.012, 0.012, seg=6)                                                  # the hook

    def bays(self):
        """The stables' unglazed openings over the mangers, one to a stall (the game's partitions stand at x -3.6, 0, 3.6)."""
        return [(x, 2.55) for x in (-4.8, -1.8, 1.8, 4.8)] if self.id == "stables" else []

    def open_fittings(self):
        """What makes the open buildings what they are (1 Dec, the model eye review: the cottage shell with blank walls).
        The game lays the forge's hearth, the anvil, the stall partitions and the hay (realm_pois_west_marches.gd); this is the
        building's own: the stables' mangers, hay racks and barred openings, the loft doors in the gables; the smithy's louvred
        vents, a tool rack of tongs and hammers on the back wall, the hood the stack comes down into."""
        w, d, h = self.w, self.d, self.h
        yb = d / 2 - T
        if self.id == "stables":
            for x, zc in self.bays():
                # the opening: an oak frame in the reveal, three iron bars, a stone sill
                y = d / 2 - T / 2
                for sx in (-1, 1):
                    bx(self.P, TIM, (x + sx * 0.32, y, zc), (0.07, T + 0.04, 0.56), bevel=0.006)
                for sz in (-1, 1):
                    bx(self.P, TIM, (x, y, zc + sz * 0.23), (0.7, T + 0.04, 0.07), bevel=0.006)
                for bxx in (-0.15, 0.0, 0.15):
                    L.cyl(self.P, IRON, (x + bxx, y, zc - 0.22), (x + bxx, y, zc + 0.22), 0.016, 0.016, seg=6)
                bx(self.P, STONE, (x, d / 2 + 0.06, zc - 0.29), (0.86, 0.16, 0.08), bevel=0.012)
                # the manger: a boarded trough on two legs, and over it the slatted hay rack leaning off the wall
                my = yb - 0.3
                bx(self.P, TIM, (x, my - 0.27, FLOOR + 0.78), (1.5, 0.05, 0.34), bevel=0.008)          # front board
                bx(self.P, TIM, (x, my, FLOOR + 0.62), (1.5, 0.58, 0.05), bevel=0.008)                  # bottom
                for sx in (-1, 1):
                    bx(self.P, TIM, (x + sx * 0.74, my, FLOOR + 0.78), (0.05, 0.58, 0.34), bevel=0.008)   # ends
                    bx(self.P, TIM, (x + sx * 0.62, my - 0.22, FLOOR + 0.3), (0.1, 0.1, 0.62), bevel=0.01)  # legs
                    L.beam(self.P, TIM, (x + sx * 0.7, yb - 0.02, FLOOR + 1.0), (x + sx * 0.7, yb - 0.45, FLOOR + 1.75), 0.06, 0.06)
                bx(self.P, TIM, (x, yb - 0.45, FLOOR + 1.75), (1.5, 0.07, 0.07), bevel=0.006)
                bx(self.P, TIM, (x, yb - 0.04, FLOOR + 1.0), (1.5, 0.07, 0.07), bevel=0.006)
                for i in range(9):
                    xx = x - 0.64 + i * 0.16
                    L.cyl(self.P, TIM, (xx, yb - 0.04, FLOOR + 1.0), (xx, yb - 0.45, FLOOR + 1.75), 0.018, 0.018, seg=6)
                # hay in the rack (behind the slats, heaped over their top) and a bed of it in the manger
                prof = [(yb - 0.03, FLOOR + 1.06), (yb - 0.4, FLOOR + 1.71), (yb - 0.36, FLOOR + 1.86), (yb - 0.18, FLOOR + 1.93),
                        (yb - 0.03, FLOOR + 1.86)]
                L.ring_loft(self.P, "w2s_thatch", [[V(x + sx * 0.7, py, pz) for py, pz in prof] for sx in (-1, 1)])
                bx(self.P, "w2s_thatch", (x, my, FLOOR + 0.7), (1.38, 0.46, 0.12), bevel=0.03)
            # the hay lofts' doors high in each gable: ledged boards, iron straps, a hoist beam over
            for sx in (-1, 1):
                fx = sx * (w / 2 + 0.05)
                zc = h + 0.95
                for i in range(4):
                    bx(self.P, TIM, (fx, -0.33 + i * 0.22, zc), (0.05, 0.21, 0.95), bevel=0.005)
                for dz in (-0.3, 0.3):
                    bx(self.P, IRON, (fx + sx * 0.03, 0.0, zc + dz), (0.012, 0.86, 0.05))
                L.beam(self.P, TIM, (sx * (w / 2 - 0.2), 0.0, h + 1.62), (sx * (w / 2 + 0.8), 0.0, h + 1.62), 0.14, 0.14)
                L.cyl(self.P, IRON, (sx * (w / 2 + 0.7), 0.0, h + 1.55), (sx * (w / 2 + 0.7), 0.0, h + 1.38), 0.04, 0.04, seg=8)
        elif self.id == "smithy":
            for sx in (-1, 1):                                     # the vents' louvres: slats leaning down to the outside
                x = sx * (w / 2 - T / 2)
                for i in range(4):
                    bx(self.P, TIM, (x, 0, 2.62 + i * 0.12), (T * 0.9, 1.1, 0.025), Matrix.Rotation(sx * 0.6, 3, 'Y'))
                bx(self.P, STONE, (sx * (w / 2 + 0.05), 0, 2.5), (0.16, 1.26, 0.08), bevel=0.012)
            # the tool rack: a board on the back wall, pegs, tongs and hammers hung on them
            rx, rz = -1.4, 2.0
            bx(self.P, TIM, (rx, yb - 0.03, rz), (2.2, 0.05, 0.18), bevel=0.01)
            for i in range(7):
                px = rx - 0.9 + i * 0.3
                L.cyl(self.P, TIM, (px, yb - 0.05, rz - 0.04), (px, yb - 0.2, rz - 0.02), 0.014, 0.014, seg=6)
                top = V(px, yb - 0.14, rz - 0.06)
                if i % 2 == 0:                                     # tongs: two reins and the jaws
                    for dx in (-0.025, 0.025):
                        L.cyl(self.P, IRON, top + V(dx, 0, 0), top + V(dx * 2.2, 0, -0.62), 0.008, 0.008, seg=5)
                    bx(self.P, IRON, top + V(0, 0, -0.7), (0.07, 0.02, 0.12))
                else:                                              # a hammer, its head down
                    L.cyl(self.P, TIM, top, top + V(0, 0, -0.38), 0.016, 0.018, seg=6)
                    bx(self.P, IRON, top + V(0, 0, -0.42), (0.13, 0.05, 0.05), bevel=0.006)
            self.forge()

    def forge(self):
        """The smithy's forge: an open-fronted hearth of stone cheeks and a fireback under a hood that gathers into the stack
        (the game lays the hearth's fire bed and the anvil: works_smithy.glb at the stack's foot, realm_pois_west_marches.gd
        _town), the bellows on their trestles with the rocking lever, a quench trough, a coal bin."""
        w, d, h = self.w, self.d, self.h
        cx, cy = w * 0.3, d * 0.18                        # the stack's centre (chimney(): the open forge's, mid-roof)
        zb = h + self.rise * 0.6 - (self.rise * 1.5 + 1.4) / 2   # its foot
        yw = d / 2 - T                                   # the back wall's inner face
        hb = 1.95                                        # the hood's lip
        # the cheeks and the fireback (the game's hearth, 1.17 m wide at the pilot's scale, stands between the cheeks)
        for sx in (-1, 1):
            c = (cx + sx * 0.79, (0.35 + yw) / 2, (FLOOR + hb) / 2)
            bx(self.P, ASH, c, (0.22, yw - 0.35, hb - FLOOR), bevel=0.02)
            self.solid(c, (0.22, yw - 0.35, hb - FLOOR))
            bx(self.P, STONE, (cx + sx * 0.79, 0.33, FLOOR + 0.95), (0.28, 0.12, 0.14), bevel=0.015)      # a drip stone on its nose
        c = (cx, yw - 0.15, (FLOOR + hb) / 2)
        bx(self.P, ASH, c, (1.36, 0.3, hb - FLOOR), bevel=0.02)
        self.solid(c, (1.36, 0.3, hb - FLOOR))
        bx(self.P, IRON, (cx, yw - 0.31, FLOOR + 1.05), (0.7, 0.03, 0.55))             # the soot-black fireback plate
        # the hood: a hollow shell of plastered stone, wide at its lip over the cheeks, drawn in to the stack (open below)
        bot = (cx - 1.05, cx + 1.05, 0.2, yw - 0.02, hb)
        top = (cx - 0.55, cx + 0.55, cy - 0.55, cy + 0.55, zb + 0.3)
        e = 0.09
        def rect(x0, x1, y0, y1, z):
            return [V(x0, y0, z), V(x1, y0, z), V(x1, y1, z), V(x0, y1, z)]
        bm = self.P.of(DAUB)
        rings = [rect(*bot), rect(*top), rect(top[0] + e, top[1] - e, top[2] + e, top[3] - e, top[4]),
                 rect(bot[0] + e, bot[1] - e, bot[2] + e, bot[3] - e, bot[4])]
        vr = [[bm.verts.new(p) for p in r] for r in rings]
        for i in range(4):
            a, b = vr[i], vr[(i + 1) % 4]
            for j in range(4):
                bm.faces.new((a[j], a[(j + 1) % 4], b[(j + 1) % 4], b[j]))
        # an iron band round the lip, a timber bressummer across its front
        for (p0, p1) in ((V(bot[0], bot[2], hb), V(bot[1], bot[2], hb)), (V(bot[0], bot[2], hb), V(bot[0], bot[3], hb)),
                         (V(bot[1], bot[2], hb), V(bot[1], bot[3], hb))):
            L.beam(self.P, IRON, p0 + V(0, 0, 0.06), p1 + V(0, 0, 0.06), 0.03, 0.12)
        bx(self.P, TIM, (cx, bot[2] + 0.06, hb - 0.08), (2.3, 0.2, 0.18), bevel=0.015)
        # the bellows: leather between two boards, on trestles left of the hearth, the nozzle through the cheek
        by, bz = 1.45, FLOOR + 0.98
        xa, xn = cx - 2.25, cx - 0.92
        L.ring_loft(self.P, "w2s_cloth", [[V(x, by + yy * hw, bz + zz * hz) for yy, zz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                                          for x, hw, hz in ((xa + 0.03, 0.42, 0.17), (xa + 0.55, 0.34, 0.15), (xn - 0.12, 0.13, 0.07))])
        for zz in (-1, 1):
            L.ring_loft(self.P, TIM, [[V(x, by + yy * hw, bz + zz * hz + dz) for yy, dz in ((-1, -0.025), (1, -0.025), (1, 0.025), (-1, 0.025))]
                                      for x, hw, hz in ((xa, 0.45, 0.19), (xa + 0.55, 0.37, 0.17), (xn - 0.1, 0.15, 0.09))])
        L.cyl(self.P, IRON, (xn - 0.14, by, bz), (cx - 0.66, by, bz), 0.05, 0.035, seg=8)
        def hz_at(x):                                    # the lower board's half-height along the bellows
            pts = ((xa, 0.19), (xa + 0.55, 0.17), (xn - 0.1, 0.09))
            for (x0, h0), (x1, h1) in zip(pts, pts[1:]):
                if x <= x1:
                    return h0 + (h1 - h0) * (x - x0) / (x1 - x0)
            return pts[-1][1]
        for tx in (xa + 0.2, xn - 0.35):
            zt = bz - hz_at(tx) - 0.05                     # the crossbar's top, under the lower board
            for sy in (-1, 1):
                L.beam(self.P, TIM, (tx, by + sy * 0.32, FLOOR), (tx, by + sy * 0.2, zt - 0.02), 0.08, 0.08)
            bx(self.P, TIM, (tx, by, zt - 0.04), (0.12, 0.6, 0.08), bevel=0.01)
        px = xa - 0.25                                   # the lever: a post, a rocking pole, a chain to the upper board
        bx(self.P, TIM, (px, by, (FLOOR + 2.15) / 2), (0.16, 0.16, 2.15 - FLOOR), bevel=0.015)
        self.solid((px, by, (FLOOR + 2.15) / 2), (0.16, 0.16, 2.15 - FLOOR))
        L.beam(self.P, TIM, (px - 0.8, by, 2.05), (xa + 0.9, by, 2.25), 0.1, 0.1)
        L.cyl(self.P, IRON, (xa + 0.8, by, 2.2), (xa + 0.8, by, bz + hz_at(xa + 0.8) + 0.01), 0.012, 0.012, seg=6)
        L.cyl(self.P, TIM, (px - 0.8, by - 0.18, 2.04), (px - 0.8, by + 0.18, 2.04), 0.03, 0.03, seg=8)
        self.solid(((xa + xn) / 2, by, (FLOOR + bz + 0.2) / 2), (xn - xa, 0.9, bz + 0.2 - FLOOR))
        # the quench trough: a hollowed stone, the water dark in it (by the door, the smith's right hand)
        tx, ty = cx + 0.55, -0.7
        tw, tl, th = 0.62, 1.25, 0.62
        bx(self.P, ASH, (tx, ty, FLOOR + 0.2), (tw, tl, 0.4), bevel=0.02)
        for sx in (-1, 1):
            bx(self.P, ASH, (tx + sx * (tw / 2 - 0.05), ty, FLOOR + th / 2 + 0.01), (0.1, tl, th - 0.02), bevel=0.015)
            bx(self.P, ASH, (tx, ty + sx * (tl / 2 - 0.05), FLOOR + th / 2 + 0.01), (tw - 0.2, 0.1, th - 0.02), bevel=0.015)
        bx(self.P, SLATE, (tx, ty, FLOOR + 0.46), (tw - 0.19, tl - 0.19, 0.12))
        self.solid((tx, ty, FLOOR + th / 2), (tw, tl, th))
        # the coal bin: a boarded box in the front corner, heaped
        kx, ky = -w / 2 + T + 0.6, -d / 2 + T + 0.75
        for sx in (-1, 1):
            bx(self.P, TIM, (kx + sx * 0.47, ky, FLOOR + 0.3), (0.06, 0.9, 0.6), bevel=0.008)
            bx(self.P, TIM, (kx, ky + sx * 0.42, FLOOR + 0.3 - (0.12 if sx < 0 else 0.0)), (0.88, 0.06, 0.6 - (0.24 if sx < 0 else 0.0)), bevel=0.008)
        heap = bmesh.new()                               # the coal: a heap of lumps (a subdivided block, its top broken up)
        res = bmesh.ops.create_cube(heap, size=1.0, matrix=Matrix.Translation(Vector((kx, ky, FLOOR + 0.27))) @ Matrix.Diagonal((0.86, 0.8, 0.5, 1.0)))
        bmesh.ops.subdivide_edges(heap, edges=heap.edges[:], cuts=5, use_grid_fill=True)
        for v in heap.verts:
            if v.co.z > FLOOR + 0.5:
                r2 = ((v.co.x - kx) / 0.43) ** 2 + ((v.co.y - ky) / 0.4) ** 2
                v.co.z += 0.08 * (1.0 - r2) + self.rng.uniform(-0.025, 0.025)
        me = bpy.data.meshes.new("tmpcoal")
        heap.to_mesh(me)
        heap.free()
        self.P.of(IRON).from_mesh(me)
        bpy.data.meshes.remove(me)
        self.solid((kx, ky, FLOOR + 0.3), (1.0, 0.9, 0.6))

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

    def ridge_vent(self):
        """A stable's cupola: four posts on the ridge, louvres between them, a small gabled cap."""
        h = self.h
        z0 = h + self.rise + 0.05
        for sx in (-1, 1):
            for sy in (-1, 1):
                bx(self.P, TIM, (sx * 0.45, sy * 0.4, z0 + 0.35), (0.1, 0.1, 0.8), bevel=0.01)
        bx(self.P, TIM, (0, 0, z0 + 0.02), (1.1, 1.0, 0.14), bevel=0.01)
        bx(self.P, TIM, (0, 0, z0 + 0.74), (1.1, 1.0, 0.1), bevel=0.01)
        for sy in (-1, 1):
            for i in range(4):
                bx(self.P, TIM, (0, sy * 0.4, z0 + 0.2 + i * 0.14), (0.82, 0.12, 0.02), Matrix.Rotation(sy * 0.6, 3, 'X'))
        for sy in (-1, 1):                                        # the cap's two boarded slopes
            R = Matrix.Rotation(sy * -0.6, 3, 'X')
            bx(self.P, "w2s_timber", (0, sy * 0.33, z0 + 0.98), (1.4, 0.8, 0.05), R, bevel=0.008)
        bx(self.P, TIM, (0, 0, z0 + 1.2), (1.45, 0.1, 0.1), bevel=0.01)
        return (0.0, 0.0, z0 + 1.2)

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
        # the stables have no fire (realm_pois_west_marches.gd: no smoke at glow 0): a louvred vent on the ridge, no stack
        chim = self.chimney() if self.id != "stables" else self.ridge_vent()
        if self.open:
            self.open_fittings()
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
