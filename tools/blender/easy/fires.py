"""FIRE RINGS AND CHARCOAL CLAMPS (easy models, 25 Nov): the wayside builds' cold hearths (wayside_build.gd _fire_ring) and the
charcoal burners' turf clamps (_clamp). Props glbs in the lore kit's frame (parts `<Part>__<set>`, art/models/props/):
  wayside_fire_ring_a.glb   a neat ring of nine soot-faced stones round a dished ash bed, charred stubs and a half-burnt log
  wayside_fire_ring_b.glb   a broken ring: two stones kicked out, a heap of ash spilling through the gap, a cracked hearthstone
  wayside_fire_ring_c.glb   a ring with a spit: two forked sticks and a crossbar over the ash, a blackened billet
  wayside_clamp.glb         a turfed charcoal clamp, unit radius (the builder scales it): a domed, cracked turf skin over the stacked
                            billets, a vent chimney with a black rim, scorch bands, split billets showing at the foot, a rake
Origin: the ground at the centre; y up. No collision (the old pieces had none).

  tools/blender/run_guarded.sh blender -b -P tools/blender/easy/fires.py -- [--review DIR]
"""
import bpy
import math
import os
import random
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "props_w2"))
from mathutils import Vector, Matrix
import w2_lib as L

REVIEW = L.arg("--review", "")
ST, TM, IR = "w2s_stone", "w2s_timber", "w2s_iron"
PROPS = os.path.join(L.ROOT, "art", "models", "props")


def tint(objs, key, rgb, k=1.0, var=0.0, seed=0):
    """Multiply a part's vertex colour by rgb (soot, char, damp earth): a per-vertex noisy lerp toward it."""
    for o in objs:
        if not o.name.endswith(key):
            continue
        att = o.data.color_attributes["Col"]
        n = len(att.data)
        buf = [0.0] * (4 * n)
        att.data.foreach_get("color", buf)
        for i in range(n):
            nz = 1.0 + var * L.fbm(Vector((i * 0.013 + seed, i * 0.007, seed)), 2)
            for c in range(3):
                buf[i * 4 + c] = buf[i * 4 + c] * (1.0 - k + k * rgb[c] * nz)
        att.data.foreach_set("color", buf)


def stone(P, c, size, yaw, tilt=0.0, bevel=0.07):
    L.box(P, ST, c, size, L.rot(yaw, tilt, tilt * 0.6), bevel=bevel)


def ash_bed(P, r, rng, depth=0.04, dish=0.03, spill=None):
    """A dished disc of ash, ragged at the rim, rippled."""
    n = 18
    rings = []
    for rr, z in ((0.0, dish * -1.0), (r * 0.4, -dish * 0.7), (r * 0.78, -dish * 0.2), (r * 0.98, 0.012), (r * 1.03, 0.0)):
        ring = []
        for k in range(n):
            a = math.tau * k / n
            w = 1.0 + 0.1 * math.sin(a * 3 + rng.random()) + rng.uniform(-0.05, 0.05)
            ring.append(Vector((math.cos(a) * rr * w, math.sin(a) * rr * w, z + depth * 0.5 + (rng.uniform(-0.006, 0.006) if rr > 0 else 0))))
        rings.append(ring)
    rings = [rings[0][:1] * n] + rings[1:]
    L.ring_loft(P, ST, rings, close_ends=False)


def charred_log(P, a, b, r, rng):
    pts = [Vector(a).lerp(Vector(b), t) for t in (0, 0.25, 0.5, 0.75, 1.0)]
    rad = [r * (0.7 + 0.3 * rng.random()) for _ in pts]
    rad[0] *= 0.8
    L.tube(P, TM, pts, rad, sides=7, cap=True)


def ring(name, variant, seed):
    rng = random.Random(seed)
    P = L.Parts()
    n = 9
    for i in range(n):
        a = math.tau * i / n + rng.uniform(-0.1, 0.1)
        s = rng.uniform(0.85, 1.2)
        r = 0.62
        out = 0.0
        if variant == "b" and i in (2, 3):
            out = 0.38 + 0.2 * (i - 2)                     # kicked out of the ring
            a += 0.2 * (i - 2.5)
        c = (math.cos(a) * (r + out), math.sin(a) * (r + out), 0.08 * s)
        size = (0.26 * s, 0.22 * s * rng.uniform(0.9, 1.2), 0.19 * s)
        tilt = rng.uniform(-0.18, 0.18)
        if variant == "b" and i in (2, 3):
            tilt = rng.uniform(0.3, 0.5)
            c = (c[0], c[1], 0.07)
        stone(P, c, size, a + math.pi / 2 + rng.uniform(-0.2, 0.2), tilt)
        if rng.random() < 0.5:                             # a small packing stone under or beside it
            stone(P, (c[0] * 1.12, c[1] * 1.12, 0.04), (0.11, 0.1, 0.07), rng.random() * 3, 0.1, 0.02)
    if variant == "b":
        stone(P, (0.0, 0.0, 0.03), (0.5, 0.42, 0.07), 0.4, 0.04, 0.03)           # the cracked hearthstone under the ash
    ash_bed(P, 0.52 if variant != "b" else 0.55, rng)
    # stubs of burnt wood: a half-burnt log across the ash, two charred sticks, a bundle of kindling ends
    charred_log(P, (-0.32, 0.08, 0.07), (0.28, -0.12, 0.08), 0.06, rng)
    charred_log(P, (-0.1, -0.28, 0.04), (0.2, 0.22, 0.05), 0.035, rng)
    charred_log(P, (0.18, 0.06, 0.04), (0.4, 0.3, 0.05), 0.03, rng)
    if variant == "c":
        for sx in (-1, 1):
            base = Vector((sx * 0.5, 0.0, 0.0))
            L.tube(P, TM, [base, base + Vector((sx * 0.02, 0, 0.45)), base + Vector((sx * 0.0, 0, 0.88))], [0.022, 0.02, 0.016], sides=6, cap=True)
            L.tube(P, TM, [base + Vector((0, 0, 0.78)), base + Vector((-sx * 0.06, 0.07, 0.95))], [0.014, 0.011], sides=5, cap=True)   # the fork
        L.tube(P, TM, [Vector((-0.55, 0, 0.92)), Vector((0.0, 0.0, 0.89)), Vector((0.55, 0, 0.92))], [0.016, 0.017, 0.016], sides=6, cap=True)
        L.cyl(P, IR, (0.12, 0.0, 0.88), (0.12, 0.0, 0.7), 0.01, 0.01, seg=5)             # an S-hook; no pot
    L.roughen(P, ST, 0.022, 7.0, seed=seed)
    L.roughen(P, TM, 0.004, 15.0, seed=seed)
    return P


def clamp():
    rng = random.Random(7)
    P = L.Parts()
    # the turf dome: a flattened hemisphere (unit radius, 0.62 high), lumpy and cracked, noise at 3 scales
    seg, ringsn = 32, 14
    rings = []
    for j in range(ringsn):
        t = j / (ringsn - 1)                              # 0 at the foot, 1 at the crown
        ang = t * math.pi * 0.5
        rr = math.cos(ang) * 1.0
        z = math.sin(ang) * 0.62 - 0.12
        ring = []
        for k in range(seg):
            a = math.tau * k / seg
            bump = 1.0 + 0.1 * L.fbm(Vector((math.cos(a) * 2.2, math.sin(a) * 2.2, t * 3.1)), 3) + (0.05 if k % 7 == 0 else 0.0) + (0.025 if j % 2 else 0.0)
            ring.append(Vector((math.cos(a) * rr * bump, math.sin(a) * rr * bump, z * bump)))
        rings.append(ring)
    rings[-1] = [Vector((rings[-1][0].x * 0.0, rings[-1][0].y * 0.0, rings[-1][0].z + 0.03))] * seg
    # the top ring collapses to the vent's rim: leave a hole of radius 0.11
    vent_r = 0.115
    rings[-1] = [Vector((math.cos(math.tau * k / seg) * vent_r, math.sin(math.tau * k / seg) * vent_r, 0.51)) for k in range(seg)]
    L.ring_loft(P, "w2s_daub", rings, close_ends=False)
    # the vent chimney: a short stack of turf with a charred inner wall
    L.cyl(P, "w2s_daub", (0, 0, 0.5), (0, 0, 0.56), 0.15, 0.13, seg=14, cap=False)
    L.cyl(P, TM, (0, 0, 0.3), (0, 0, 0.545), 0.1, 0.1, seg=12, cap=False)
    # side vents round the skirt: black mouths with a stick-ring edge
    for k in range(5):
        a = math.tau * k / 5 + 0.3
        c = Vector((math.cos(a) * 0.9, math.sin(a) * 0.9, 0.02))
        R = L.rot(a - math.pi / 2)
        L.box(P, TM, c + Vector((0, 0, 0.04)), (0.12, 0.07, 0.07), R, bevel=0.01)
    # billets showing at the foot: split logs stacked on end, a pile of unburnt wood beside, a rake
    for k in range(9):
        a = math.tau * k / 9 + rng.uniform(-0.2, 0.2)
        r = 1.02 + rng.uniform(0, 0.08)
        L.cyl(P, TM, (math.cos(a) * r, math.sin(a) * r, 0.0), (math.cos(a) * (r - 0.12), math.sin(a) * (r - 0.12), 0.1 + rng.uniform(0, 0.05)), 0.045, 0.04, seg=7)
    for k in range(4):
        L.cyl(P, TM, (1.25 + k * 0.01, -0.25 + k * 0.1, 0.07 + (k % 2) * 0.1), (1.7, -0.3 + k * 0.1, 0.07 + (k % 2) * 0.1), 0.06, 0.055, seg=7)
    L.tube(P, TM, [Vector((-1.35, 0.4, 0.0)), Vector((-0.55, 0.9, 0.5)), Vector((-0.05, 1.2, 0.85))], [0.02, 0.02, 0.018], sides=5, cap=True)
    L.box(P, TM, (-0.05, 1.2, 0.86), (0.3, 0.03, 0.04), L.rot(-0.3), bevel=0.005)
    L.roughen(P, TM, 0.005, 12.0, seed=11)
    return P


def main():
    L.reset()
    jobs = {"wayside_fire_ring_a": ring("FireRing", "a", 3), "wayside_fire_ring_b": ring("FireRing", "b", 9),
            "wayside_fire_ring_c": ring("FireRing", "c", 17), "wayside_clamp": clamp()}
    keep = []
    for i, (fn, P) in enumerate(jobs.items()):
        objs = L.finish(P, "Part", smooth_keys=("w2s_daub",))
        for o in objs:                                     # `<Part>__<set>`, the lore kit's contract
            o.name = o.name.replace("__w2s_", "__")
            o.data.name = o.name
            o.location.x = i * 3.4
        # soot and char: the stones black on their faces, the timber charred, the turf damp earth
        tint(objs, "__stone", (0.34, 0.32, 0.31), 0.7, 0.3, i)
        tint(objs, "__timber", (0.16, 0.14, 0.13), 0.85, 0.4, i)
        if fn == "wayside_clamp":
            tint(objs, "__daub", (0.62, 0.5, 0.34), 0.9, 0.5, i)
            tint(objs, "__timber", (0.5, 0.36, 0.22), 0.6, 0.3, i)
        keep.append((fn, objs))
    L.vertex_ao([o for _, g in keep for o in g], samples=20, dist=0.25)
    os.makedirs(PROPS, exist_ok=True)
    allobjs = [o for _, g in keep for o in g]
    for fn, objs in keep:
        for o in objs:
            o.location.x = 0.0
        extra = []
        if fn == "wayside_clamp":                          # the old clamp was solid: a convex hull of the dome
            C = L.Parts()
            L.cyl(C, "col", (0, 0, -0.1), (0, 0, 0.5), 1.0, 0.3, seg=14)
            hull = L.colonly(C, "Clamp")
            hull.name = hull.data.name = "Clamp-convcolonly"
            extra = [hull]
            hull.hide_render = True
        L.export(objs + extra, os.path.join(PROPS, fn + ".glb"), fn, fix=False)
        print("MODEL", fn, sum(L.tris(o) for o in objs), "tris")
        for o in objs:
            o.location.x = [k for k, _ in keep].index(fn) * 3.4
    L.save_blend("fires")
    if REVIEW:
        L.review("fires", REVIEW, [((5.0, -7.5, 4.2), (5.2, 0.0, 0.2), 38), ((0.0, -2.4, 1.5), (0.0, 0, 0.1), 45),
                                   ((6.8, -2.4, 1.5), (6.8, 0, 0.3), 45), ((10.2, -4.2, 2.2), (10.2, 0.0, 0.5), 45)],
                 size=(1280, 720), samples=40, warm=[((0.0, 0.0, 0.5), 12.0), ((3.4, 0, 0.5), 12.0), ((6.8, 0, 0.5), 12.0)], moon=1.4, ground=0.0)


if __name__ == "__main__":
    main()
