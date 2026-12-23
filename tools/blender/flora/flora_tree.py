"""The Realm's trees, authored in Blender: every species and variant TreeBody and the flora place.

  tools/blender/run_guarded.sh blender -b --python tools/blender/flora/flora_tree.py -- --id oak_0 --stage build
      stages: build (model, LODs, collision, export GLB, save .blend), imp (the impostor cell), review (night turntable,
      close-up, LOD strip), imp_assemble (the impostor atlas from every cell; --id unused)

A tree is grown from a species recipe (seeded by its id, so a variant is always the same tree):
    trunk     a swept stem with taper, root flare and buttresses that run out into the roots, gnarl, a slight S-bend
    roots     tubes that leave the flare and dive into the soil (the game seats the tree 0.6 m down on slopes)
    limbs     up to three branch levels by the species' rules (phyllotaxis, angles, tropism, droop, whorls for conifers)
    leaves    cards on the twigs from art/textures/flora/flora_leaf_* (crossed pairs, bent, normals bent out of the crown
              so a clump shades round, per-cluster hue and value from the variant's palette)
Each part carries the wind channels (flora_lib docstring): bark UV2 = (branch weight, branch phase), CUSTOM0 = (ao, moss,
level, 0); leaves UV2 = the weight and phase of the twig they hang from, CUSTOM0 = (flutter weight, flutter phase, crown
occlusion, 1).
Objects in the GLB (art/models/flora/<id>.glb):
    LOD0_bark / LOD0_leaf   the full tree                              (to the near range, ~30-38 m)
    LOD1_bark / LOD1_leaf   no twigs, fewer sides, 45 % of the cards x1.35
    LOD2_bark / LOD2_leaf   trunk and limbs, 16 % of the cards x2.1
    IMP                     two crossed cards on art/textures/flora/flora_impostor_* (the far range)
    CAP_<n>                 collision capsules (local Y = axis, scale (r, half length, r)): trunk, flare, roots, low limbs
    META                    scale (crown radius, height, trunk radius at 1 m)
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from mathutils import Matrix, Vector

import flora_lib as F
from flora_lib import Vector as V

# species: bark kind, variant count, tall (casts, collides), leaf cells per variant
SPECIES = {
    "oak": ("oak", 4, True), "birch": ("birch", 3, True), "pine": ("pine", 4, True), "willow": ("willow", 3, True),
    "snag": ("dead", 4, True), "sapling": ("oak", 3, False), "fruit": ("charred", 3, True), "cypress": ("cypress", 2, True),
    "yew": ("yew", 2, True), "windtree": ("willow", 2, True),
}
ORDER = [s for s in SPECIES]
IMP_COLS, IMP_ROWS, IMP_W, IMP_H = 8, 4, 256, 256


def all_ids():
    return ["%s_%d" % (s, v) for s in ORDER for v in range(SPECIES[s][1])]


def imp_cell(tid):
    return all_ids().index(tid)


# --- the tree being grown --------------------------------------------------------------------------------------------

class Branch:
    def __init__(self, pts, radii, level, phase, w0, wtip, parent=None, cap=False, root=False):
        self.pts = pts
        self.radii = radii
        self.level = level
        self.phase = phase
        self.w0 = w0
        self.wtip = wtip
        self.parent = parent
        self.cap = cap
        self.root = root
        self.length = F.plen(pts)
        self.cum = [0.0]
        for i in range(1, len(pts)):
            self.cum.append(self.cum[-1] + (pts[i] - pts[i - 1]).length)

    def weight(self, i):
        t = self.cum[i] / max(self.length, 1e-4)
        return self.w0 + (self.wtip - self.w0) * t ** 1.3

    def weight_at(self, t):
        return self.w0 + (self.wtip - self.w0) * F.clamp(t) ** 1.3


class Tree:
    def __init__(self, tid):
        self.id = tid
        sp, v = tid.rsplit("_", 1)
        self.species = sp
        self.v = int(v)
        self.rng = random.Random(hash_str(tid))
        self.branches = []
        self.leaves = []          # [pos, dir, size, cell, (w, phase), tint, hang]
        self.h = 0.0
        self.trunk_r = 0.0
        self.bark = SPECIES[sp][0]
        self.tall = SPECIES[sp][2]
        self.moss = 0.4
        self.root_az = []
        self.flare = 0.6
        self.flare_h = 0.9
        self.buttress = 0.25
        self.gnarl = 0.06
        self.palette = [(1, 1, 1)]
        self.leaf_tint_k = 0.16

    # trunk ring profile: flare, buttresses toward the roots, gnarl
    def trunk_prof(self, pts):
        def prof(k, a, d):
            y = max(pts[k].z, 0.0)
            m = 1.0 + self.flare * math.exp(-y / self.flare_h)
            if self.root_az:
                az = math.atan2(d.y, d.x)
                b = 0.0
                for ra in self.root_az:
                    c = math.cos(az - ra)
                    b = max(b, c ** 9 if c > 0 else 0.0)
                m += self.buttress * b * math.exp(-y / (self.flare_h * 1.3))
            m *= 1.0 + self.gnarl * F.n3(pts[k] + d * 0.5, 1.3, self.v)
            return m
        return prof


def hash_str(s):
    h = 2166136261
    for ch in s:
        h = ((h ^ ord(ch)) * 16777619) & 0xFFFFFFFF
    return h


# --- growth helpers ------------------------------------------------------------------------------------------------

def radii_for(pts, r0, r1, ex=0.85):
    L = F.plen(pts)
    out = []
    acc = 0.0
    for k in range(len(pts)):
        if k:
            acc += (pts[k] - pts[k - 1]).length
        out.append(F.lerp(r0, r1, (acc / max(L, 1e-4)) ** ex))
    return out


WTIP = [0.0, 0.5, 0.82, 1.0]


def grow(T, br, P, depth_max):
    """Recursive limbs off `br` by the recipe P (per child level lists, as the code trees had)."""
    rng = T.rng
    d = br.level
    if d >= depth_max:
        return
    cd = d + 1
    nc = P["n"][cd]
    total = br.length
    az = rng.uniform(0, 2 * math.pi)
    for k in range(nc):
        t = F.lerp(P["start"][cd], 0.97, (k + rng.uniform(0.2, 0.8)) / nc)
        p, pdir = F.at(br.pts, t)
        az += 2.39996 + rng.uniform(-0.3, 0.3)
        side, side2 = F.ortho_frame(pdir)
        sd = (side * math.cos(az) + side2 * math.sin(az)).normalized()
        ang = P["angle"][cd] * rng.uniform(0.8, 1.2)
        dr = (pdir * math.cos(ang) + sd * math.sin(ang)).normalized()
        L = total * P["len"][cd] * rng.uniform(0.75, 1.15) * (1.0 - P.get("cone", 0.0) * t)
        if L < 0.3:
            continue
        ri = min(int(t * (len(br.radii) - 1)), len(br.radii) - 1)
        pr = br.radii[ri]
        r0 = max(pr * P["r"][cd], 0.012)
        st = p - dr * pr * 0.6
        cp = F.path(rng, st, dr, L, P["seg"][cd], P["up"][cd], P["wig"][cd], P.get("droop", [0, 0, 0, 0])[cd], min_z=1.2)
        w0 = br.weight_at(t)
        ph = (br.phase + rng.uniform(-0.12, 0.12)) % 1.0 if d > 0 else rng.random()
        wt = max(w0 + 0.1, WTIP[cd] * P.get("wk", 1.0))
        child = Branch(cp, radii_for(cp, r0, r0 * 0.22), cd, ph, w0, min(wt, 1.0), br, cap=P.get("broken", False) and cd == 1 and rng.random() < 0.4)
        T.branches.append(child)
        if cd >= P["leaf_from"]:
            n_l = max(1, int(child.length * P["leaf_per"]))
            for j in range(n_l):
                tt = F.lerp(0.3, 1.0, (j + rng.random()) / n_l)
                q, qd = F.at(cp, tt)
                T.leaves.append([q, qd, None, None, (child.weight_at(tt), ph), None, False])
        grow(T, child, P, depth_max)


def add_trunk(T, pts, r0, r1, ex=0.85):
    br = Branch(pts, radii_for(pts, r0, r1, ex), 0, 0.0, 0.0, 0.0)
    br.trunk = True
    br.cap = r1 > 0.05                    # a stem that ends thick (a pollard's head, a broken top) is closed
    T.branches.append(br)
    return br


def add_roots(T, n, r, reach, rise=1.6):
    rng = T.rng
    az = rng.uniform(0, 2 * math.pi)
    T.root_az = []
    for k in range(n):
        az += 2 * math.pi / n * rng.uniform(0.8, 1.2)
        T.root_az.append(az)
        d = V((math.cos(az), math.sin(az), 0))
        sd = d.cross(V((0, 0, 1)))
        L = reach * rng.uniform(0.7, 1.25)
        pts = []
        radii = []
        for j in range(9):
            t = j / 8
            z = F.lerp(r * rise, -0.6, t ** 0.65) + math.sin(t * math.pi) * 0.12
            pts.append(d * (r * 0.35 + L * t) + V((0, 0, z)) + sd * math.sin(t * 4.0 + az) * 0.22 * t)
            radii.append(F.lerp(r * 0.5, r * 0.07, t ** 0.8))
        T.branches.append(Branch(pts, radii, 1, 0.0, 0.0, 0.0, None, root=True))
        if k % 2 == 0:
            f0 = pts[3]
            fk = (d + sd * (1 if k % 4 == 0 else -1) * 0.9 - V((0, 0, 0.15))).normalized()
            fp = [f0, f0 + fk * L * 0.3 + V((0, 0, -0.12)), f0 + fk * L * 0.55 + V((0, 0, -0.45))]
            T.branches.append(Branch(fp, [radii[3] * 0.75, radii[3] * 0.45, radii[3] * 0.15], 2, 0.0, 0.0, 0.0, None, root=True))


def trunk_path(T, base, lean, length, seg, wig, sbend=0.0):
    pts = F.path(T.rng, base, lean, length, seg, 0.0, wig)
    if sbend:
        ph = T.rng.uniform(0, 6.28)
        out = []
        for i, p in enumerate(pts):
            t = i / (len(pts) - 1)
            out.append(p + V((math.sin(t * 5.0 + ph), math.cos(t * 4.0 + ph), 0)) * sbend * t)
        pts = out
    return pts


# --- species ---------------------------------------------------------------------------------------------------------

PAL = {
    "emerald": [(0.85, 1.05, 0.8), (0.7, 1.0, 0.9), (1.0, 1.05, 0.7), (0.75, 0.9, 0.95)],
    "teal": [(0.7, 1.0, 1.1), (0.8, 1.05, 0.95), (0.65, 0.95, 1.15)],
    "copper": [(1.15, 0.85, 0.6), (1.05, 0.7, 0.5), (1.2, 1.0, 0.55)],
    "gold": [(1.1, 1.0, 0.8), (1.0, 0.85, 0.7), (1.15, 1.1, 0.85)],
    "dark": [(0.85, 0.95, 0.95), (0.75, 0.9, 0.9), (0.9, 1.0, 0.85)],
    "grey": [(0.95, 0.95, 0.95), (0.85, 0.9, 0.95)],
}


def make_oak(T):
    rng, v = T.rng, T.v
    T.moss = 0.75
    T.h = rng.uniform(15.0, 22.0) * (0.82 if v == 0 else 1.0)
    T.trunk_r = rng.uniform(0.7, 1.0) * (T.h / 19.0)
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.55, 1.1, 0.35, 0.07
    add_roots(T, 6 + v % 3, T.trunk_r, T.trunk_r * 3.4)
    lean = V((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), 1))
    pts = trunk_path(T, V((0, 0, -0.6)), lean, T.h * rng.uniform(0.66, 0.74), 0.7, 0.16, 0.35)
    tr = add_trunk(T, pts, T.trunk_r * 1.12, T.trunk_r * 0.1, 0.7)
    P = {"n": [0, 6 + v % 3, 5, 3], "angle": [0, 1.12, 0.8, 0.7], "len": [0, 0.88, 0.5, 0.42], "start": [0, 0.33, 0.2, 0.25],
         "up": [0, 0.035, 0.03, 0.05], "r": [0, 0.62, 0.55, 0.55], "seg": [0, 0.9, 0.8, 0.6], "wig": [0, 0.3, 0.45, 0.5],
         "leaf_from": 2, "leaf_per": 3.0}
    grow(T, tr, P, 3)
    T.cards = dict(cell=13 if v == 3 else 0, size=(1.35, 1.9), per=2, out=0.5, upb=0.3)
    T.palette = PAL["copper"] if v == 3 else PAL["emerald"]


def make_birch(T):
    rng, v = T.rng, T.v
    T.moss = 0.15
    T.h = rng.uniform(9.0, 14.0)
    stems = 3 if v == 2 else 1
    T.trunk_r = rng.uniform(0.17, 0.25) * (1.0 if stems == 1 else 0.78)
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.4, 0.5, 0.15, 0.03
    add_roots(T, 4, T.trunk_r, 0.9, 1.3)
    for s in range(stems):
        lean = V((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), 1))
        if stems > 1:
            a = 2 * math.pi * s / stems + rng.random()
            lean += V((math.cos(a), math.sin(a), 0)) * 0.22
        pts = trunk_path(T, V((lean.x * 0.25, lean.y * 0.25, -0.5)), lean, T.h * rng.uniform(0.82, 1.0), 0.7, 0.06, 0.15)
        tr = add_trunk(T, pts, T.trunk_r * 1.08, T.trunk_r * 0.18)
        P = {"n": [0, 14 if stems == 1 else 9, 5, 3], "angle": [0, 0.8, 0.6, 0.5], "len": [0, 0.38, 0.5, 0.45], "start": [0, 0.3, 0.2, 0.3],
             "up": [0, 0.05, -0.1, -0.2], "r": [0, 0.45, 0.6, 0.6], "seg": [0, 0.7, 0.5, 0.4], "wig": [0, 0.3, 0.45, 0.5],
             "cone": 0.55, "leaf_from": 2, "leaf_per": 2.3, "droop": [0, 0.05, 0.35, 0.6]}
        grow(T, tr, P, 3)
    T.cards = dict(cell=15 if v == 1 else 1, size=(1.1, 1.5), per=2, out=0.35, upb=0.0, hang_tilt=0.5)
    T.palette = PAL["gold"] if v == 1 else PAL["emerald"]


def make_pine(T):
    rng, v = T.rng, T.v
    T.moss = 0.2
    T.h = rng.uniform(12.0, 19.0) if T.species == "pine" else rng.uniform(3.0, 4.5)
    T.trunk_r = rng.uniform(0.3, 0.45) * T.h / 15.0
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.45, 0.6, 0.2, 0.03
    add_roots(T, 5, T.trunk_r, 1.5, 1.4)
    pts = trunk_path(T, V((0, 0, -0.6)), V((rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04), 1)), T.h, 0.8, 0.05)
    tr = add_trunk(T, pts, T.trunk_r, 0.03, 0.9)
    crown_w = T.h * rng.uniform(0.25, 0.33) * (1.15 if v == 3 else 1.0)
    whorls = int(T.h / 0.75)
    az = rng.uniform(0, 6.28)
    for wh in range(whorls):
        t = F.lerp(0.2, 0.97, wh / whorls)
        z = t * T.h - 0.6
        bare = t < 0.24 and T.species == "pine"
        for k in range(4 + rng.randint(0, 2)):
            az += 2.39996 + rng.uniform(-0.4, 0.4)
            reach = (crown_w * (1.0 - t) ** 0.9 + 0.35) * rng.uniform(0.8, 1.15) * (0.45 if bare else 1.0)
            d = V((math.cos(az), math.sin(az), rng.uniform(-0.35, -0.08))).normalized()
            bp = F.path(rng, V((0, 0, z)), d, reach, 1.0, 0.2, 0.15)
            br_r = max(T.trunk_r * (1.0 - t) * 0.34, 0.022)
            ph = rng.random()
            b = Branch(bp, radii_for(bp, br_r, br_r * 0.3), 1, ph, 0.0, 0.65 if not bare else 0.3)
            T.branches.append(b)
            if bare:
                continue
            n_s = max(1, int(reach / 0.55))
            for j in range(n_s):
                tt = F.lerp(0.25, 1.0, j / n_s)
                q, qd = F.at(bp, tt)
                flat = V((qd.x, qd.y, qd.z * 0.3 - 0.06 + 0.9 * max(0.0, t - 0.82))).normalized()
                T.leaves.append([q, flat, None, None, (b.weight_at(tt), ph), None, "spray"])
    top, _ = F.at(pts, 0.985)
    for k in range(3):
        T.leaves.append([top - V((0, 0, 0.9 + 0.35 * k)), V((rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), 1)).normalized(), None, None, (0.3, 0.5), None, "tuft"])
    T.cards = dict(cell=2, size=(1.3, 1.8) if T.species == "pine" else (0.8, 1.1), per=2, out=0.0, upb=0.0)
    T.palette = PAL["teal"] if v % 2 else PAL["dark"]


def make_willow(T):
    rng, v = T.rng, T.v
    dead = v == 2
    T.moss = 0.6
    T.h = rng.uniform(8.0, 11.0)
    T.trunk_r = rng.uniform(0.5, 0.7)
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.6, 0.8, 0.4, 0.09
    add_roots(T, 5, T.trunk_r, 2.2)
    lean = V((rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35), 1))
    pts = trunk_path(T, V((0, 0, -0.6)), lean, rng.uniform(2.6, 3.6), 0.5, 0.25)
    tr = add_trunk(T, pts, T.trunk_r * 1.2, T.trunk_r * 0.8)
    P = {"n": [0, 5, 4, 3], "angle": [0, 0.75, 0.7, 0.8], "len": [0, 1.9, 0.55, 0.5], "start": [0, 0.75, 0.3, 0.3],
         "up": [0, 0.06, -0.05, -0.25], "r": [0, 0.6, 0.55, 0.5], "seg": [0, 0.7, 0.55, 0.45], "wig": [0, 0.4, 0.5, 0.6],
         "leaf_from": 2, "leaf_per": 1.1 if not dead else 0.7, "droop": [0, 0.0, 0.2, 0.5]}
    grow(T, tr, P, 3 if not dead else 2)
    if dead:
        T.bark = "dead"
        T.cards = dict(cell=9, size=(1.8, 2.8), per=1, out=0.0, upb=0.0, hang=True)
        T.palette = PAL["grey"]
    else:
        T.cards = dict(cell=3, size=(2.0, 3.0), per=2, out=0.0, upb=0.0, hang=True, dome=1, dome_cell=14 if v == 1 else 1)   # (v1: the lantern pods on its dome only: an accent)
        T.palette = PAL["teal"]


def make_snag(T):
    rng, v = T.rng, T.v
    T.moss = 0.35 if v != 2 else 0.0
    T.bark = "charred" if v == 2 else "dead"
    T.h = {0: rng.uniform(6.0, 9.0), 1: rng.uniform(8.0, 11.0), 2: rng.uniform(9.0, 14.0), 3: rng.uniform(7.0, 9.0)}[v]
    T.trunk_r = rng.uniform(0.38, 0.58)
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.5, 0.9, 0.35, 0.1
    add_roots(T, 5, T.trunk_r, 2.2)
    P = {"n": [0, 5, 2], "angle": [0, 0.9, 0.7], "len": [0, 0.35, 0.5], "start": [0, 0.4, 0.3], "up": [0, 0.08, 0.1],
         "r": [0, 0.45, 0.55], "seg": [0, 0.5, 0.4], "wig": [0, 0.55, 0.6], "leaf_from": 2, "leaf_per": 0.5, "broken": True}
    halves = 2 if v == 3 else 1
    for k in range(halves):
        off = V((0.2, 0.05, 0)) * (1 if k == 0 else -1) * T.trunk_r * (1.0 if halves == 2 else 0.0)
        lean = V((rng.uniform(-0.18, 0.18), rng.uniform(-0.18, 0.18), 1)) + off * 1.2
        pts = trunk_path(T, V((0, 0, -0.6)) + off, lean, T.h * (1.0 if k == 0 else 0.62), 0.6, 0.2, 0.25)
        tr = add_trunk(T, pts, T.trunk_r * (1.12 if halves == 1 else 0.82), T.trunk_r * 0.42)
        tr.cap = True
        grow(T, tr, P, 2)
    T.cards = dict(cell=8, size=(1.2, 1.8), per=1, out=0.6, upb=0.35)
    T.palette = PAL["grey"]


def make_sapling(T):
    rng, v = T.rng, T.v
    if v == 2:
        make_pine(T)
        T.bark = "pine"
        T.tall = False
        return
    T.moss = 0.2
    T.bark = "oak" if v == 0 else "birch"
    T.h = rng.uniform(2.6, 4.5)
    T.trunk_r = rng.uniform(0.05, 0.09)
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.3, 0.2, 0.0, 0.03
    pts = trunk_path(T, V((0, 0, -0.3)), V((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), 1)), T.h, 0.4, 0.25)
    tr = add_trunk(T, pts, T.trunk_r, 0.01)
    P = {"n": [0, 6, 3], "angle": [0, 0.8, 0.7], "len": [0, 0.4, 0.5], "start": [0, 0.3, 0.3], "up": [0, 0.1, 0.0],
         "r": [0, 0.5, 0.6], "seg": [0, 0.35, 0.3], "wig": [0, 0.4, 0.5], "cone": 0.5, "leaf_from": 1, "leaf_per": 2.4, "wk": 1.4}
    grow(T, tr, P, 2)
    T.cards = dict(cell=0 if v == 0 else 1, size=(0.75, 1.05), per=2, out=0.6, upb=0.35)
    T.palette = PAL["emerald"]


def make_fruit(T):
    rng, v = T.rng, T.v
    T.moss = 0.0
    T.h = rng.uniform(3.6, 5.0)
    T.trunk_r = rng.uniform(0.16, 0.24)
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.5, 0.4, 0.25, 0.1
    add_roots(T, 4, T.trunk_r, 1.0)
    pts = trunk_path(T, V((0, 0, -0.5)), V((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), 1)), rng.uniform(1.1, 1.6), 0.3, 0.35)
    tr = add_trunk(T, pts, T.trunk_r * 1.25, T.trunk_r * 0.85)
    P = {"n": [0, 4, 3, 2], "angle": [0, 0.8, 0.7, 0.6], "len": [0, 1.9, 0.5, 0.45], "start": [0, 0.8, 0.3, 0.3],
         "up": [0, 0.14, 0.05, 0.0], "r": [0, 0.72, 0.55, 0.5], "seg": [0, 0.35, 0.3, 0.25], "wig": [0, 0.55, 0.65, 0.65],
         "leaf_from": 2, "leaf_per": 1.0, "broken": True}
    grow(T, tr, P, 3)
    T.cards = dict(cell=7 if v == 2 else 8, size=(0.7, 1.0) if v == 2 else (0.9, 1.3), per=1 if v != 2 else 2, out=0.6, upb=0.3)
    T.palette = PAL["copper"] if v == 2 else PAL["grey"]


def make_cypress(T):
    rng, v = T.rng, T.v
    T.moss = 0.1
    T.h = rng.uniform(9.0, 12.5) * (1.0 if v == 0 else 0.78)
    T.trunk_r = rng.uniform(0.18, 0.26)
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.45, 0.5, 0.3, 0.05
    add_roots(T, 4, T.trunk_r, 0.9)
    pts = trunk_path(T, V((0, 0, -0.6)), V((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), 1)), T.h, 0.8, 0.03)
    tr = add_trunk(T, pts, T.trunk_r, 0.03)
    w = T.h * rng.uniform(0.1, 0.13)
    n = int(T.h * 13.0)
    for k in range(n):
        t = F.lerp(0.06, 0.98, k / (n - 1))
        wr = w * (F.smooth(0.0, 0.2, t) * (1.0 - t ** 1.5) + 0.1)
        az = rng.uniform(0, 6.28)
        outw = V((math.cos(az), math.sin(az), 0))
        base = V((0, 0, t * T.h - 0.6))
        if wr > 0.25 and k % 2 == 0:
            bp = [base, base + (outw + V((0, 0, 0.9))).normalized() * wr * 0.7]
            T.branches.append(Branch(bp, [0.035, 0.012], 1, rng.random(), 0.0, 0.4))
        p = outw * wr * 0.35 + base
        T.leaves.append([p, (outw * 0.45 + V((0, 0, 1))).normalized(), None, None, (0.25 + 0.4 * wr / w, rng.random()), None, "spindle", wr / w])
    T.cards = dict(cell=4, size=(1.2, 1.7), per=1, out=0.0, upb=0.0)
    T.palette = PAL["dark"]


def make_yew(T):
    rng, v = T.rng, T.v
    T.moss = 0.5
    T.h = rng.uniform(4.5, 6.5)
    T.trunk_r = rng.uniform(0.34, 0.48)
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.6, 0.7, 0.55, 0.12
    add_roots(T, 6, T.trunk_r, 1.7)
    pts = trunk_path(T, V((0, 0, -0.6)), V((rng.uniform(-0.1, 0.1), rng.uniform(-0.1, 0.1), 1)), T.h * 0.38, 0.4, 0.2)
    tr = add_trunk(T, pts, T.trunk_r * 1.2, T.trunk_r * 0.7)
    P = {"n": [0, 6 + v, 4, 3], "angle": [0, 1.0, 0.8, 0.7], "len": [0, 2.3, 0.6, 0.5], "start": [0, 0.35, 0.3, 0.3],
         "up": [0, 0.12, 0.04, 0.02], "r": [0, 0.6, 0.5, 0.5], "seg": [0, 0.45, 0.4, 0.35], "wig": [0, 0.35, 0.45, 0.5],
         "leaf_from": 2, "leaf_per": 2.0}
    grow(T, tr, P, 3)
    T.cards = dict(cell=5, size=(1.1, 1.5), per=2, out=0.5, upb=0.3)
    T.palette = PAL["dark"]


def make_windtree(T):
    rng, v = T.rng, T.v
    T.moss = 0.45
    T.h = rng.uniform(3.6, 5.2)
    T.trunk_r = rng.uniform(0.15, 0.22)
    T.flare, T.flare_h, T.buttress, T.gnarl = 0.5, 0.4, 0.3, 0.1
    add_roots(T, 4, T.trunk_r, 1.0)
    pts = []
    for j in range(10):
        t = j / 9
        pts.append(V((t ** 1.5 * T.h * 0.8, math.sin(t * 3.0 + v) * 0.2, -0.5 + t * T.h * 0.78 - t * t * T.h * 0.12)))
    tr = add_trunk(T, pts, T.trunk_r * 1.25, T.trunk_r * 0.35)
    P = {"n": [0, 6, 3, 2], "angle": [0, 0.55, 0.5, 0.5], "len": [0, 0.5, 0.5, 0.4], "start": [0, 0.45, 0.3, 0.3],
         "up": [0, -0.06, -0.04, 0.0], "r": [0, 0.55, 0.55, 0.5], "seg": [0, 0.35, 0.3, 0.25], "wig": [0, 0.3, 0.4, 0.5],
         "leaf_from": 2, "leaf_per": 2.0}
    grow(T, tr, P, 3)
    T.cards = dict(cell=6, size=(0.9, 1.25), per=2, out=0.9, upb=0.05)
    T.palette = PAL["emerald"] if v == 0 else PAL["copper"]


MAKERS = {"oak": make_oak, "birch": make_birch, "pine": make_pine, "willow": make_willow, "snag": make_snag,
          "sapling": make_sapling, "fruit": make_fruit, "cypress": make_cypress, "yew": make_yew, "windtree": make_windtree}


# --- meshes ----------------------------------------------------------------------------------------------------------

# 25 Nov (Luke's 10x triangle order): a quarter of the anchors, every card 2 triangles (1 row, was 2), 8-sided trunks, fewer limb rings,
# the thin twigs left to the leaf cards: oak LOD0 10.8k -> ~1.1k triangles, LOD1 3.4k -> ~0.35k, LOD2 1.1k -> ~0.11k
MAX_CARDS = {"oak": 130, "willow": 88, "pine": 90, "yew": 80, "birch": 88, "windtree": 62, "sapling": 36, "fruit": 44}   # (26 Nov: ~12 % fewer)
BARK_BUDGET = (None, 130, 30)   # 1 Dec (Luke, AAA bar): LOD0 has no budget: every twig that carries a card is drawn (bark_mesh)
PR = [1.0]
STRIDE = (2, 6, 9)          # every n-th point of a limb per LOD (LOD0 every 2nd: bark_mesh)


# 26 Nov (the 144 fps order): the share of each leaf-atlas cell that holds leaf, (across from, across to, along from, along to),
# measured on flora_leaf_albedo.png (alpha > 0.10, 2 % margin): a card is cut to it, so it no longer shades the empty texels
LEAF_CROP = {0: (0.058, 0.958, 0.0, 0.991), 1: (0.042, 0.893, 0.0, 0.807), 2: (0.134, 0.907, 0.0, 0.991), 3: (0.123, 0.981, 0.0, 0.987),
             4: (0.082, 0.913, 0.0, 0.965), 5: (0.248, 0.739, 0.0, 0.868), 6: (0.048, 0.813, 0.0, 0.827), 7: (0.226, 0.987, 0.0, 0.92),
             8: (0.115, 0.971, 0.0, 0.877), 9: (0.175, 0.844, 0.0, 0.991), 10: (0.134, 0.932, 0.0, 0.872), 11: (0.164, 0.922, 0.0, 0.819),
             12: (0.183, 0.801, 0.0, 0.918), 13: (0.054, 0.979, 0.0, 0.991), 14: (0.013, 0.831, 0.0, 0.788), 15: (0.195, 1.0, 0.0, 0.739)}
CROP_BY_RECT = {F.cell_rect(c): v for c, v in LEAF_CROP.items()}


HULL_VERTS = 6                  # 26 Nov (the 144 fps order): a leaf card is ONE polygon, the convex hull of its cell's opaque texels, <= 6 corners


def leaf_hull(rect):
    return F.leaf_hull(rect, HULL_VERTS)


def card1(mb, *a, **k):
    k.setdefault("segs", 1)
    if len(a) > 4 and "crop" not in k and k["segs"] == 1:
        hull = leaf_hull(a[4])
        if hull is not None:
            k["hull"] = hull
            return F.card(mb, *a, **k)
    if len(a) > 4 and "crop" not in k:
        k["crop"] = CROP_BY_RECT.get(tuple(a[4]))
    return F.card(mb, *a, **k)

SIDES = {  # level -> sides per LOD
    0: (6, 4, 3), 1: (4, 3, 3), 2: (3, 3, 0), 3: (3, 0, 0),
}


def bark_mesh(T, lod, prune=1.0):
    mb = F.MB()
    tile = {"oak": (1.6, 1.6), "pine": (1.3, 1.3), "birch": (1.0, 1.0), "willow": (1.3, 1.3), "dead": (1.2, 1.2),
            "charred": (1.2, 1.2), "yew": (1.0, 1.0), "cypress": (0.9, 0.9)}[T.bark]
    lo, hi = crown_box(T)
    cc = (lo + hi) * 0.5
    crad = (hi - lo) * 0.5
    wood = []                                               # LOD0's limbs: every LOD's cards are seated on them (leaf_mesh, on_wood), so a
    if lod == 0:                                            # far crown keeps its near shape (LOD1's bark is little more than the trunk)
        T.wood = wood
    for br in T.branches:
        lv = br.level if not br.root else 1
        sides = SIDES[min(lv, 3)][lod]
        if br.root and lod == 2:
            continue
        if br.root and br.level >= 2 and lod >= 1:
            continue
        if sides == 0:
            continue
        r_scale = br.radii[0]
        if lod == 0:
            r_scale = max(r_scale, LEAFY_R) if getattr(br, "leafy", False) else r_scale
            # 1 Dec (Luke: "leaves are floating"; the 25 Nov budget pruned the twigs the cards hang on and drew the rest 3-sided):
            # every limb is drawn round enough to read up close, a leaf-bearing twig always, a bare one down to 1 cm
            sides = max(8, min(10, int(r_scale * 9) + 6)) if lv == 0 else max(4 if r_scale < 0.02 else 5, min(8, int(r_scale * 40) + 5))
            if lv >= 2 and r_scale < 0.01 and not getattr(br, "leafy", False):
                continue
        elif lod >= 1 and lv > 0 and r_scale < 0.05 * (lod * 2 + 1) * prune:
            continue
        pts = br.pts
        radii = br.radii
        if len(pts) > 3:
            st_ = STRIDE[lod] if lv > 0 else max(1, STRIDE[lod] - 1)
            keep = [i for i in range(len(pts)) if i % st_ == 0 or i == len(pts) - 1]
            pts = [pts[i] for i in keep]
            radii = [radii[i] for i in keep]
            idxmap = keep
        else:
            idxmap = list(range(len(pts)))
        if lod == 0 and getattr(br, "leafy", False):
            radii = [max(r, LEAFY_R) for r in radii]         # a twig that holds cards reads from below at night (Pilot x2.4: 5 cm)
        if lod == 0 and not br.cap and not br.root and len(pts) > 1:
            # a limb ends in a tapered point, not a sawn-off ring (a broken limb, br.cap, keeps its stub)
            d = (pts[-1] - pts[-2]).normalized()
            pts = list(pts) + [pts[-1] + d * max(radii[-1] * 2.5, 0.02)]
            radii = list(radii) + [radii[-1] * 0.08]
            idxmap = list(idxmap) + [idxmap[-1]]
        is_trunk = getattr(br, "trunk", False)
        prof = T.trunk_prof(pts) if is_trunk else (lambda k, a, d, p=pts: 1.0 + 0.08 * F.n3(p[k] + d * 0.3, 2.3, T.v))

        def ao(p, d, k, br=br, lv=lv):
            o = F.clamp(0.5 + max(p.z, 0.0) * 0.28, 0.5, 1.0)
            if br.parent is not None:
                t = br.cum[idxmap[k]] / max(br.length, 1e-3)
                o *= F.lerp(0.62, 1.0, F.smooth(0.0, 0.18, t))
            q = V(((p.x - cc.x) / max(crad.x, 0.5), (p.y - cc.y) / max(crad.y, 0.5), (p.z - cc.z) / max(crad.z, 0.5)))
            if q.length < 1.0 and p.z > 2.0:
                o *= F.lerp(0.7, 1.0, q.length)
            if d.z < -0.2:
                o *= 0.86
            return F.clamp(o)

        def moss(p, d, k, lv=lv):
            m = T.moss * (F.smooth(0.15, 0.75, d.z) * (0.9 if lv <= 1 else 0.4) + math.exp(-max(p.z, 0.0) / 1.2) * 0.9)
            return F.clamp(m * (0.55 + 0.45 * F.n3(p, 1.7, 3.0 + T.v)))

        wfn = (lambda k, br=br: br.weight(idxmap[k]))
        if not br.root:
            wood.append((pts, radii, [br.weight(i) for i in idxmap], br.phase))
        if is_trunk:
            # 2 Dec (the model review: willow, windtree, snag: the trunk's first ring sat across its lean, its high side out of the
            # ground on a slope, and the open stem showed its hollow): the stem goes on straight down and closes in a rounded foot
            sink = pts[0] - V((0, 0, 0.6))
            pts = [sink - V((0, 0, 0.35)), sink] + list(pts)
            radii = [radii[0] * 0.04, radii[0] * 0.85] + list(radii)
            idxmap = [idxmap[0], idxmap[0]] + list(idxmap)
            prof = T.trunk_prof(pts)
        elif br.parent is not None and not br.root and len(pts) > 1:
            # 2 Dec (the model review: snag_0's top, windtree_1: a limb stood 3-5 cm clear of the one it grows from, where the
            # parent's drawn line (every STRIDE-th point) cuts the corner its base sat on): each limb starts back inside its parent
            d0 = (pts[1] - pts[0]).normalized()
            pts = [pts[0] - d0 * (radii[0] + 0.08)] + list(pts)
            radii = [radii[0]] + list(radii)
            idxmap = [idxmap[0]] + list(idxmap)
            prof = (lambda k, a, d, p=pts: 1.0 + 0.08 * F.n3(p[k] + d * 0.3, 2.3, T.v))
        F.sweep(mb, pts, radii, sides, tile=tile, weight=wfn, phase=br.phase, level=min(lv, 3), ao=ao, moss=moss,
                prof=prof, cap=br.cap or (lv >= 1 and not br.root and lod > 0 and radii[-1] > 0.04))
    return mb


def crown_box(T):
    ps = [l[0] for l in T.leaves] or [V((0, 0, T.h * 0.6))]
    lo = V((min(p.x for p in ps), min(p.y for p in ps), min(p.z for p in ps)))
    hi = V((max(p.x for p in ps), max(p.y for p in ps), max(p.z for p in ps)))
    return lo, hi


def on_wood(T, p, sway):
    """`p` and its sway seated on the nearest limb LOD0 draws at least SEAT_R thick (T.wood, set by bark_mesh), when it is more than
    SEAT_GAP off it. 1 Dec (Luke, Corvin's Mere: "these trees are broken, leaves are floating"): the 25 Nov budget pruned the twigs
    the anchors grow on (oak_0's a median 0.7 m, to 3.9 m, off any drawn wood; pine_0's 1.0 m) and the willow strands were thrown up
    to 1.4 m off theirs. LOD0 now draws every leaf-bearing twig (mark_leafy); this keeps each card and strand top on wood, with
    that wood's own sway, and seats the far LODs' cards where LOD0's are."""
    best, q, sw = float("inf"), None, sway
    for pts, rs, ws, ph in getattr(T, "wood", ()):
        for i in range(len(pts) - 1):
            if rs[i] + rs[i + 1] < 2.0 * SEAT_R:
                continue
            a, ab = pts[i], pts[i + 1] - pts[i]
            t = F.clamp((p - a).dot(ab) / max(ab.length_squared, 1e-9))
            d = (a + ab * t - p).length
            if d < best:
                best, q, sw = d, a + ab * t, (F.lerp(ws[i], ws[i + 1], t), ph)
    return (p, sway) if q is None or best <= SEAT_GAP else (q, sw)


SEAT_GAP = 0.02
LEAFY_R = 0.02                  # the thinnest a leaf-bearing twig is drawn at LOD0 (bark_mesh)
SEAT_R = LEAFY_R                # (every leaf-bearing twig is drawn at least this thick: a card stays on its own twig, off only its tip)


def leaf_mesh(T, lod):
    """Cards on the leaf anchors. LOD1 keeps 45 % of the anchors (x1.35), LOD2 16 % (x2.1): chosen by a spatial hash
    so the kept ones spread evenly over the crown. Every card is seated on LOD0's wood (on_wood)."""
    mb = F.MB()
    if not T.leaves:
        return mb
    cfg = T.cards
    rng = random.Random(hash_str(T.id + "cards"))
    lo, hi = crown_box(T)
    c = (lo + hi) * 0.5
    rad = V((max((hi.x - lo.x) * 0.5, 1.0), max((hi.y - lo.y) * 0.5, 1.0), max((hi.z - lo.z) * 0.5, 1.0)))
    # the budget: at most MAX_CARDS anchors (a big crown keeps an even share of its anchors, its cards grown to keep the cover)
    cap = MAX_CARDS.get(T.species, 520)
    share = min(1.0, cap / max(len(T.leaves), 1))
    keep_p = (1.0, 0.4, 0.15)[lod] * share
    grow_k = (1.0, 1.4, 2.2)[lod] * (1.0 / math.sqrt(share)) ** 0.75
    rect = F.cell_rect(cfg["cell"])
    hang = cfg.get("hang", False)
    pal = T.palette

    def nfn(p):
        q = V(((p.x - c.x) / rad.x, (p.y - c.y) / rad.y, (p.z - c.z) / rad.z))
        return (q.normalized() + V((0, 0, 0.35))).normalized() if q.length > 1e-4 else V((0, 0, 1))

    def tint_at(p, salt):
        # per-cluster colour: a broad patch over the crown picks the palette entry, a fine jitter varies the value
        f = 0.5 + 0.5 * F.n3(p, 0.35, salt)
        a = pal[int(f * len(pal)) % len(pal)]
        b = pal[(int(f * len(pal)) + 1) % len(pal)]
        k = F.smooth(0.3, 0.7, (f * len(pal)) % 1.0)
        col = F.mixc(a, b, k)
        val = rng.uniform(1.0 - T.leaf_tint_k, 1.0 + T.leaf_tint_k * 0.6)
        top = F.clamp((p.z - c.z) / rad.z)
        return (col[0] * val * (1 + 0.1 * top), col[1] * val * (1 + 0.05 * top), col[2] * val * (1 - 0.08 * top))

    for i, L in enumerate(T.leaves):
        p, d, _, _, sway, _, kind = L[:7]
        hsh = ((hash_str("%d" % i) >> 3) % 1000) / 1000.0
        if hsh >= keep_p and not (kind == "tuft"):
            continue
        p, sway = on_wood(T, p, sway)
        s = rng.uniform(*cfg["size"]) * grow_k
        q = V(((p.x - c.x) / rad.x, (p.y - c.y) / rad.y, (p.z - c.z) / rad.z))
        occl = F.clamp(0.25 + 0.75 * min(q.length, 1.0) ** 0.8)
        outw = V((p.x - c.x, p.y - c.y, 0))
        outw = outw.normalized() if outw.length > 1e-4 else V((1, 0, 0))
        tint = tint_at(p, 1.7)
        ph = rng.random()
        if kind == "spray":
            # pine: a flat spray along the branch and a second one crossing it upright
            side = d.cross(V((0, 0, 1))).normalized()
            card1(mb, p - d * s * 0.2, d, side, s, rect, bend=0.08, sway=sway, flutter_phase=ph, occl=occl, normal_fn=nfn,
                   tint=tint, width=0.95, held=0.1)
            card1(mb, p - d * s * 0.2, d, (V((0, 0, 1)) * 0.7 + side * 0.3).normalized(), s, rect, bend=0.06, sway=sway,
                   flutter_phase=(ph + 0.37) % 1, occl=occl, normal_fn=nfn, tint=tint, width=0.7, held=0.1)
            continue
        if kind == "tuft":
            side, _ = F.ortho_frame(d)
            for k in range(2):
                sd = side @ Matrix.Rotation(k * math.pi / 2, 3, d) if False else (side * math.cos(k * 1.57) + d.cross(side) * math.sin(k * 1.57))
                card1(mb, p, d, sd, s * 0.9, rect, bend=0.05, sway=sway, flutter_phase=ph, occl=1.0, normal_fn=nfn, tint=tint,
                       width=0.6, held=0.2)
            continue
        if kind == "spindle":
            wr = L[7] if len(L) > 7 else 1.0
            s2 = s * F.clamp(wr + 0.35, 0.45, 1.0)
            side = outw.cross(V((0, 0, 1))).normalized()
            card1(mb, p - d * s2 * 0.3, d, side, s2, rect, bend=0.1, sway=sway, flutter_phase=ph, occl=occl, normal_fn=nfn,
                   tint=tint, width=0.75, held=0.15)
            continue
        if hang:
            # strands hanging round the crown's rim, the rim's longest (a dome with a curtain, not a slab)
            rr = F.clamp(V((p.x - c.x, p.y - c.y, 0)).length / max(rad.x, rad.y, 1.0))
            n = 4 if lod == 0 else 2
            for k in range(n):
                ra = rng.uniform(0, 2 * math.pi)
                sd = V((math.cos(ra), math.sin(ra), 0))
                ln = s * rng.uniform(0.6, 1.2) * (0.55 + 0.6 * rr)
                off = V((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * s * 0.25 + outw * (0.15 + 0.5 * rr)
                top, sway_k = on_wood(T, p + off, sway)          # each strand hangs from the limb, not from the air beside it
                card1(mb, top, V((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), -1)), sd, ln, rect,
                       bend=-0.06, sway=sway_k, flutter_phase=rng.random(), occl=occl, normal_fn=nfn, tint=tint, width=0.34, held=0.05)
            if cfg.get("dome") and k % 1 == 0 and rng.random() < 0.6:
                up = (outw * 0.4 + V((0, 0, 0.8)) + V((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 0))).normalized()
                side, _ = F.ortho_frame(up)
                card1(mb, p - up * s * 0.1, up, side, s * 0.7, F.cell_rect(cfg.get("dome_cell", 1)), bend=0.15, sway=sway, flutter_phase=ph,
                       occl=occl, normal_fn=nfn, tint=hcol3(tint, 0.9), width=0.9)
            continue
        up = (d * cfg["out"] + outw * 0.3 + V((0, 0, cfg["upb"])) + V((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * 0.35).normalized()
        if cfg.get("hang_tilt"):
            up = (up + V((0, 0, -cfg["hang_tilt"]))).normalized()
        side, s2v = F.ortho_frame(up)
        rot = rng.uniform(0, math.pi)
        for k in range(cfg["per"]):
            a = rot + math.pi * k / cfg["per"] + rng.uniform(-0.2, 0.2)
            sd = (side * math.cos(a) + s2v * math.sin(a)).normalized()
            card1(mb, p - up * s * 0.12, up, sd, s, rect, bend=0.14, sway=sway, flutter_phase=(ph + 0.31 * k) % 1.0, occl=occl,
                   normal_fn=nfn, tint=tint, flip=rng.random() < 0.5, width=1.0, held=0.08)
    return mb


def hcol3(c, k):
    return (c[0] * k, c[1] * k, c[2] * k)


def impostor_mesh(T, frame):
    """Two crossed cards (both faces drawn) on the tree's impostor cell; frame = (half width, bottom z, height)."""
    mb = F.MB()
    hw, z0, hh = frame
    cell = imp_cell(T.id)
    cx, cy = cell % IMP_COLS, cell // IMP_COLS
    pu, pv = 1.0 / (IMP_COLS * IMP_W), 1.0 / (IMP_ROWS * IMP_H)
    u0, u1 = cx / IMP_COLS + pu, (cx + 1) / IMP_COLS - pu
    v1, v0 = 1.0 - cy / IMP_ROWS - pv, 1.0 - (cy + 1) / IMP_ROWS + pv
    for ax in (V((1, 0, 0)), V((0, 1, 0))):
        nf = ax.cross(V((0, 0, 1)))
        ps = [ax * -hw + V((0, 0, z0)), ax * hw + V((0, 0, z0)), ax * hw + V((0, 0, z0 + hh)), ax * -hw + V((0, 0, z0 + hh))]
        idx = [mb.vert(p) for p in ps]
        uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        w = [(0.0, 0.0), (0.0, 0.0), (0.4, 0.0), (0.4, 0.0)]
        c0 = [(0.0, 0.0, 1.0, 0.0)] * 4
        mb.face(idx, uvs, w, c0, [(1, 1, 1)] * 4, [-nf] * 4)
    return mb


def capsules(T):
    """Collision capsules [a, b, r] (Blender space) for every wood tube between COL_Y0 and COL_Y1: trunk, roots, low limbs,
    pieces up to COL_SEG m at the widest radius there. The trunk is cut finer (TRUNK_SEG m) and takes the radius of each
    piece's middle, flare included: one radius from the foot for the whole height stopped the walker 0.5-0.9 m off the bark."""
    COL_Y0, COL_Y1, COL_SEG, COL_MIN_R, COL_MIN_TRUNK_R, TRUNK_SEG = 0.15, 3.4, 1.2, 0.07, 0.03, 0.6
    out = []
    for br in T.branches:
        is_trunk = getattr(br, "trunk", False)
        min_r = COL_MIN_TRUNK_R if is_trunk else COL_MIN_R
        pts, radii = list(br.pts), list(br.radii)
        if is_trunk:                                      # points at most half a piece apart
            pts, radii = [br.pts[0]], [br.radii[0]]
            for i in range(1, len(br.pts)):
                p0, p1 = br.pts[i - 1], br.pts[i]
                n = max(1, math.ceil((p1 - p0).length / (TRUNK_SEG * 0.5)))
                for j in range(1, n + 1):
                    pts.append(p0.lerp(p1, j / n))
                    radii.append(br.radii[i - 1] + (br.radii[i] - br.radii[i - 1]) * j / n)
            for k, p in enumerate(pts):
                y = max(p.z, 0.0)
                radii[k] *= 1.0 + T.flare * math.exp(-y / T.flare_h) + T.buttress * 0.5 * math.exp(-y / (T.flare_h * 1.3))
        seg = TRUNK_SEG - 0.01 if is_trunk else COL_SEG
        a = -1
        r = 0.0
        for k, p in enumerate(pts):
            rk = radii[k]
            inside = p.z + rk > COL_Y0 and p.z - rk < COL_Y1 and rk >= min_r
            if a >= 0:
                closes = (not inside) or (pts[a] - p).length >= seg or k == len(pts) - 1
                if inside:
                    r = max(r, rk)
                if closes:
                    b = k if inside else k - 1
                    if b > a:
                        out.append((pts[a].copy(), pts[b].copy(), radii[(a + b) // 2] if is_trunk else r))
                    a = k if inside and k < len(pts) - 1 else -1
                    r = rk if a >= 0 else 0.0
            elif inside:
                a = k
                r = rk
    return out


# --- stages ----------------------------------------------------------------------------------------------------------

def grow_tree(tid):
    T = Tree(tid)
    MAKERS[T.species](T)
    mark_leafy(T)
    return T


def mark_leafy(T):
    """Flag each limb that holds a leaf anchor (the nearest limb to it) and its parents: LOD0 draws them all, whatever their size."""
    limbs = [b for b in T.branches if not b.root]
    for b in T.branches:
        b.leafy = False
    for L in T.leaves:
        p = L[0]
        best, hit = 1e9, None
        for b in limbs:
            for i in range(len(b.pts) - 1):
                a, ab = b.pts[i], b.pts[i + 1] - b.pts[i]
                t = F.clamp((p - a).dot(ab) / max(ab.length_squared, 1e-9))
                d = (a + ab * t - p).length_squared
                if d < best:
                    best, hit = d, b
        while hit is not None and not hit.leafy:
            hit.leafy = True
            hit = hit.parent


def build(tid):
    F.reset()
    T = grow_tree(tid)
    bark_mat = F.bark_material(T.bark)
    leaf_mat = F.card_material("flora_leaf", "flora_leaf", glow=(0.45, 1.0, 0.85))
    imp_mat = F.card_material("flora_impostor", "flora_impostor")
    objs = []
    stats = {}
    for lod in range(3):
        bm = bark_mesh(T, lod)
        for _ in range(12):                                 # the bark's triangle budget per LOD: thin limbs go until it holds
            if BARK_BUDGET[lod] is None or bm.tris() <= BARK_BUDGET[lod]:
                break
            PR[0] *= 1.3
            bm = bark_mesh(T, lod, PR[0])
        PR[0] = 1.0
        ob = bm.build("LOD%d_bark" % lod, bark_mat)
        for p in ob.data.polygons:
            p.use_smooth = True
        objs.append(ob)
        stats["bark%d" % lod] = bm.tris()
        lm = leaf_mesh(T, lod)
        if lm.f:
            ol = lm.build("LOD%d_leaf" % lod, leaf_mat)
            objs.append(ol)
            stats["leaf%d" % lod] = lm.tris()
    lo, hi = F.bounds([o for o in objs if o.name.startswith("LOD0")])
    half = max(abs(lo.x), abs(hi.x), abs(lo.y), abs(hi.y)) + 0.2
    z0 = -0.6
    hh = max(hi.z - z0 + 0.2, 2 * half)                  # a square cell: the card is as wide as the tree is tall or wide
    frame = (hh / 2.0, z0, hh)
    imb = impostor_mesh(T, frame)
    oi = imb.build("IMP", imp_mat)
    objs.append(oi)
    stats["imp"] = imb.tris()
    caps = capsules(T)
    for i, (a, b, r) in enumerate(caps):
        objs.append(F.empty("CAP_%02d" % i, (a + b) * 0.5, axis=(b - a), scale=(r, max((b - a).length * 0.5, 0.01), r)))
    lo2, hi2 = crown_box(T)
    spread = max(hi2.x - lo2.x, hi2.y - lo2.y) * 0.5 if T.leaves else 2.0
    spread = max(spread, 1.5 if T.tall else 0.6)
    r1 = T.trunk_r * (1.0 + T.flare * math.exp(-1.0 / T.flare_h))
    objs.append(F.empty("META", V((0, 0, 0)), scale=(spread, T.h, T.trunk_r)))
    bpy.context.scene["flora_frame"] = frame
    path = os.path.join(F.MODELS, tid + ".glb")
    F.export_glb(path, objs)
    print("FLORA tree", tid, "h %.1f r %.2f spread %.1f caps %d" % (T.h, T.trunk_r, spread, len(caps)), stats)
    F.save_blend(os.path.join(F.BLEND, tid + ".blend"))


def _open(tid):
    bpy.ops.wm.open_mainfile(filepath=os.path.join(F.BLEND, tid + ".blend"))


def _emit_materials():
    """Unlit passes for the impostor: albedo (texture x colour x occlusion, alpha-clipped) and the camera-space normal."""
    out = {}
    for which in ("albedo", "normal"):
        for src in list(bpy.data.materials):
            if src.name.startswith("pass_"):
                continue
            m = src.copy()
            m.name = "pass_%s_%s" % (which, src.name)
            nt = m.node_tree
            bsdf = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
            outn = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL")
            if bsdf is None:
                continue
            em = nt.nodes.new("ShaderNodeEmission")
            tp = nt.nodes.new("ShaderNodeBsdfTransparent")
            mix = nt.nodes.new("ShaderNodeMixShader")
            alpha_link = next((l for l in nt.links if l.to_socket == bsdf.inputs["Alpha"]), None)
            if alpha_link:
                nt.links.new(alpha_link.from_socket, mix.inputs[0])
            else:
                mix.inputs[0].default_value = 1.0
            nt.links.new(tp.outputs[0], mix.inputs[1])
            nt.links.new(em.outputs[0], mix.inputs[2])
            nt.links.new(mix.outputs[0], outn.inputs[0])
            if which == "albedo":
                bl = next((l for l in nt.links if l.to_socket == bsdf.inputs["Base Color"]), None)
                if bl:
                    nt.links.new(bl.from_socket, em.inputs[0])
                else:
                    em.inputs[0].default_value = bsdf.inputs["Base Color"].default_value
            else:
                nl = next((l for l in nt.links if l.to_socket == bsdf.inputs["Normal"]), None)
                vt = nt.nodes.new("ShaderNodeVectorTransform")
                vt.vector_type = "NORMAL"
                vt.convert_from = "WORLD"
                vt.convert_to = "CAMERA"
                if nl:
                    nt.links.new(nl.from_socket, vt.inputs[0])
                else:
                    geo = nt.nodes.new("ShaderNodeNewGeometry")
                    nt.links.new(geo.outputs["Normal"], vt.inputs[0])
                # Blender's camera space looks down -Z: a normal facing the camera has +Z already; map to 0..1
                ma = nt.nodes.new("ShaderNodeVectorMath")
                ma.operation = "MULTIPLY_ADD"
                nt.links.new(vt.outputs[0], ma.inputs[0])
                ma.inputs[1].default_value = (0.5, 0.5, 0.5)
                ma.inputs[2].default_value = (0.5, 0.5, 0.5)
                nt.links.new(ma.outputs[0], em.inputs[0])
            out[(which, src.name)] = m
    return out


def imp(tid):
    _open(tid)
    sc = F.cycles(24)
    sc.cycles.max_bounces = 64                # (the total caps the transparent bounces too: 0 drew every alpha card as an opaque quad)
    sc.cycles.diffuse_bounces = 0
    sc.cycles.glossy_bounces = 0
    sc.cycles.transmission_bounces = 0
    sc.cycles.volume_bounces = 0
    sc.cycles.transparent_max_bounces = 64
    F.view(sc, "Raw")
    sc.render.film_transparent = True
    sc.render.image_settings.color_depth = "16"
    frame = tuple(sc.get("flora_frame"))
    hw, z0, hh = frame
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = not o.name.startswith("LOD0")
    passes = _emit_materials()
    cam = bpy.data.objects.new("ImpCam", bpy.data.cameras.new("ImpCam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.sensor_fit = "VERTICAL"
    cam.data.ortho_scale = hh
    sc.render.resolution_x, sc.render.resolution_y = IMP_W, IMP_H
    # looking along +Y (front) and along -X (side), averaged: the card shows a tree seen from its sides
    tiles = {}
    for which in ("albedo", "normal"):
        acc = None
        for k, (loc, rot) in enumerate(((V((0, -60, z0 + hh / 2)), (math.pi / 2, 0, 0)), (V((60, 0, z0 + hh / 2)), (math.pi / 2, 0, math.pi / 2)))):
            cam.location = loc
            cam.rotation_euler = rot
            for o in bpy.data.objects:
                if o.type == "MESH" and o.data.materials:
                    src = o.data.materials[0].name.replace("pass_albedo_", "").replace("pass_normal_", "")
                    o.data.materials[0] = passes.get((which, src), o.data.materials[0])
            p = os.path.join(F.CELLS, "imp_%02d_%s_%d.png" % (imp_cell(tid), which, k))
            sc.render.filepath = p
            bpy.ops.render.render(write_still=True)
            tiles[(which, k)] = p
    print("FLORA imp", tid, imp_cell(tid))


def imp_assemble():
    F.reset()
    W, H = IMP_COLS * IMP_W, IMP_ROWS * IMP_H
    A = np.zeros((H, W, 4), np.float32)
    N = np.zeros((H, W, 3), np.float32)
    N[..., 2] = 1.0
    for i, tid in enumerate(all_ids()):
        pa = os.path.join(F.CELLS, "imp_%02d_albedo_0.png" % i)
        if not os.path.exists(pa):
            print("FLORA imp missing", tid)
            continue
        al = [F.load_png(os.path.join(F.CELLS, "imp_%02d_albedo_%d.png" % (i, k))) for k in (0, 1)]
        nr = [F.load_png(os.path.join(F.CELLS, "imp_%02d_normal_%d.png" % (i, k))) for k in (0, 1)]
        a = np.maximum(al[0][..., 3], al[1][..., 3])
        w0 = al[0][..., 3:4]
        w1 = al[1][..., 3:4]
        ws = np.maximum(w0 + w1, 1e-4)
        rgb = (al[0][..., :3] + al[1][..., :3]) / ws                     # (premultiplied: the sum over the coverage)
        nn = (nr[0][..., :3] + nr[1][..., :3]) / ws
        rgb = F.dilate(np.clip(rgb, 0, 1), a, 24) ** (1 / 2.2)
        nn = F.dilate(np.clip(nn, 0, 1), a, 24)
        y0 = (i // IMP_COLS) * IMP_H
        x0 = (i % IMP_COLS) * IMP_W
        A[y0:y0 + IMP_H, x0:x0 + IMP_W, :3] = rgb
        A[y0:y0 + IMP_H, x0:x0 + IMP_W, 3] = np.clip(a * 1.1, 0, 1)
        N[y0:y0 + IMP_H, x0:x0 + IMP_W] = nn
    F.save_png(os.path.join(F.TEX, "flora_impostor_albedo.png"), A, True)
    F.save_png(os.path.join(F.TEX, "flora_impostor_normal.png"), N, False)
    # the trans map of the impostor: flat translucency, full occlusion, no glow
    T = np.zeros((H, W, 3), np.float32)
    T[..., 0] = 0.5
    T[..., 1] = 1.0
    F.save_png(os.path.join(F.TEX, "flora_impostor_trans.png"), T, False)
    print("FLORA impostor atlas", A.shape)


def review(tid):
    _open(tid)
    # the impostor's material was made before its atlas existed (build runs before imp_assemble): make it again on the atlas
    imp_o = bpy.data.objects.get("IMP")
    old = bpy.data.materials.get("flora_impostor")
    if imp_o is not None and old is not None:
        old.name = "flora_impostor_old"
        imp_o.data.materials[0] = F.card_material("flora_impostor", "flora_impostor")
    F.night_stage(True)
    meshes = [o for o in bpy.data.objects if o.type == "MESH" and not o.name.startswith("RV_")]
    lod0 = [o for o in meshes if o.name.startswith("LOD0")]
    for o in meshes:
        o.hide_render = o not in lod0
    sp = tid.rsplit("_", 1)[0]
    F.render_views(lod0, os.path.join(F.REVIEW, "%s_turn.png" % tid), [(-90, 8), (0, 8), (90, 8), (180, 25)], res=(320, 480), samples=32, fill=1.6)
    lo, hi = F.bounds(lod0)
    h = hi.z
    tgt = V((0, 0, min(h * 0.45, 6.0)))
    cam = V((h * 0.35 + 2.0, -h * 0.45 - 2.5, 1.6))
    F.closeup(os.path.join(F.REVIEW, "%s_close.png" % tid), cam, tgt, res=(1280, 720), lens=32, samples=40)
    # the LODs side by side (LOD0, LOD1, LOD2, impostor) at a middle distance
    groups = [[o for o in meshes if o.name.startswith(p)] for p in ("LOD0", "LOD1", "LOD2", "IMP")]
    tiles = []
    for gi, g in enumerate(groups):
        for o in meshes:
            o.hide_render = o not in g
        p = os.path.join(F.REVIEW, "%s_lod%d.png" % (tid, gi))
        F.render_views(g, p, [(-60, 6)], res=(320, 480), samples=24, fill=1.5)
        tiles.append(p)
    ims = [F.load_png(p)[..., :3] for p in tiles]
    F.save_png(os.path.join(F.REVIEW, "%s_lods.png" % tid), np.concatenate(ims, axis=1), False)
    for p in tiles:
        os.remove(p)


if __name__ == "__main__":
    a = F.args()
    st = a.get("stage", "build")
    if st == "imp_assemble":
        imp_assemble()
    else:
        for tid in str(a.get("id", "oak_0")).split(","):
            {"build": build, "imp": imp, "review": review}[st](tid)
