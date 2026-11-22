"""THE HOLLOW OAK (core/life/secrets/site_wood.gd _oak), sculpted. It was a CreatureMesh of tubes: fourteen staves of living wood in a ring
(the mouth open on +x), the lips of the mouth, a lintel, roots, two dead limbs from the broken crown. Now ONE signed-distance sculpt in the
manner of wonder_hollow_king.py: the staves as chains of round cones fused into a gnarled shell, fissured bark, the mouth's thick rolled lips
and the root lintel, creeping roots, two snapped limbs, the weathering in the vertex colour, decimated.

  tools/blender/run.sh secret_oak.py -- [--preview DIR]

  art/models/props/ss_oak.glb   SsOak__bark. Origin at the oak's foot (ground), y up, the mouth toward +x, the staves' radius 2.35 -> 1.75, 6.5-10.5 m high.
                                The game's own cylinder colliders (site_wood.gd) stay.
"""
import math
import os
import random
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quad_sdf as Q
import r37_west as W

VOX = 0.16
N = 14
MOUTH = 0.0


def P3(x, y, z):
    return np.array([x, y, z], dtype=np.float32)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a + 1e-9), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def angdiff(a, b):
    return (a - b + math.pi) % math.tau - math.pi


def field():
    F = Q.Field()
    rng = random.Random(4242)
    for i in range(N):
        a = math.tau * i / N
        if abs(angdiff(a, MOUTH)) < 0.55:
            continue
        h = rng.uniform(6.5, 10.5) * (0.75 if abs(angdiff(a, MOUTH)) < 0.9 else 1.0)
        pts = []
        for q in range(7):
            t = q / 6.0
            r = 2.35 + (1.75 - 2.35) * math.sqrt(t) + math.sin(t * 5.0 + i) * 0.12
            aa = a + math.sin(t * 3.0 + i * 1.7) * 0.05
            pts.append((P3(math.cos(aa) * r, -0.5 + t * h, math.sin(aa) * r), (0.72 + (0.36 - 0.72) * t) * (0.6 if q == 6 else 1.0) * 1.18))
        for q in range(6):
            F.add(Q.RoundCone(pts[q][0], pts[q + 1][0], pts[q][1], pts[q + 1][1]), 0.35, "stave")
    for s in (-1.0, 1.0):                                                  # the lips of the mouth: thick rolled ridges
        a2 = MOUTH + s * 0.58
        pp = [(P3(math.cos(a2) * (2.4 + (1.9 - 2.4) * t), -0.4 + t * 4.8, math.sin(a2) * (2.4 + (1.9 - 2.4) * t)), (0.5 + (0.36 - 0.5) * t) * 1.15) for t in (0, 0.2, 0.4, 0.6, 0.8, 1.0)]
        for q in range(5):
            F.add(Q.RoundCone(pp[q][0], pp[q + 1][0], pp[q][1], pp[q + 1][1]), 0.3, "lip")
    arc = []
    for q in range(7):                                                     # the lintel over the mouth
        t3 = q / 6.0
        a3 = MOUTH - 0.62 + t3 * 1.24
        arc.append(P3(math.cos(a3) * 2.1, 2.7 + math.sin(t3 * math.pi) * 0.5, math.sin(a3) * 2.1))
    for q in range(6):
        F.add(Q.RoundCone(arc[q], arc[q + 1], 0.6, 0.6), 0.3, "lip")
    for i in range(11):                                                    # roots
        a4 = math.tau * (i + 0.3) / 11.0
        if abs(angdiff(a4, MOUTH)) < 0.45:
            continue
        ln = rng.uniform(2.5, 4.5)
        rp = []
        for q in range(6):
            t4 = q / 5.0
            r4 = 2.0 + t4 * ln
            rp.append((P3(math.cos(a4 + t4 * 0.2) * r4, 0.7 * (1.0 - t4) - t4 * 0.45, math.sin(a4 + t4 * 0.2) * r4), 0.62 + (0.14 - 0.62) * t4))
        for q in range(5):
            F.add(Q.RoundCone(rp[q][0], rp[q + 1][0], rp[q][1], rp[q + 1][1]), 0.3, "root")
    for s2 in (1.0, -1.0):                                                 # two dead limbs from the broken crown
        a5 = math.pi + s2 * 1.2
        base = P3(math.cos(a5) * 1.8, 8.0, math.sin(a5) * 1.8)
        lp = [base, base + P3(math.cos(a5) * 1.6, 1.4, math.sin(a5) * 1.6), base + P3(math.cos(a5) * 3.4, 1.9, math.sin(a5) * 3.0 + 0.6), base + P3(math.cos(a5) * 4.6, 2.2, math.sin(a5) * 3.9 + 1.0)]
        for q, (r0, r1) in enumerate(((0.52, 0.38), (0.38, 0.24), (0.24, 0.1))):
            F.add(Q.RoundCone(lp[q], lp[q + 1], r0, r1), 0.2, "limb")
    F.sub(Q.Box((0.0, -3.05, 0.0), (20.0, 3.0, 20.0), 0.0), 0.0)
    return F


def displace(P, N_):
    ang = np.arctan2(P[:, 2], P[:, 0])
    rho = np.sqrt(P[:, 0] ** 2 + P[:, 2] ** 2)
    arc = ang * np.maximum(rho, 1.5)
    g1, g2 = Q.voronoi(np.stack([arc, P[:, 1] * 0.22, rho * 0.6], 1).astype(np.float32), 0.8, 19)
    ridge = smooth(0.03, 0.22, g2 - g1)
    big = (Q.fbm(P, 0.15, 3, 23) - 0.5) * 2.0
    fine = (Q.fbm(P, 1.1, 2, 29) - 0.5) * 2.0
    dn = -0.17 * (1.0 - ridge) + 0.05 * ridge + 0.1 * big + 0.03 * fine
    return P + N_ * dn[:, None], ridge


def tones(P, N_, ridge, ao):
    y = P[:, 1]
    v = 0.38 + 0.12 * Q.fbm(P, 0.3, 3, 41)
    col = np.stack([v * 1.05, v * 0.98, v * 0.9], 1)
    col *= (0.3 + 0.8 * smooth(0.0, 0.7, ridge))[:, None]
    foot = 1.0 - smooth(-0.5, 2.5, y)
    moss = np.clip(Q.fbm(P, 0.4, 3, 47) - 0.4, 0.0, 1.0) * 2.2 * np.clip(N_[:, 1] * 1.3, 0.0, 1.0) * (0.3 + 0.7 * foot)
    col = col * (1.0 - np.clip(moss, 0, 0.7)[:, None]) + np.array([0.24, 0.3, 0.14], dtype=np.float32) * np.clip(moss, 0, 0.7)[:, None]
    col *= (0.4 + 0.6 * ao)[:, None]
    return np.clip(col, 0.0, 1.0).astype(np.float32)


def make_object(name, Pg, quads, rgba):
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
    ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    ca.data.foreach_set("color", rgba.astype(np.float32).ravel())
    me.color_attributes.active_color = ca
    me.color_attributes.render_color_index = 0
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def asset():
    W.reset()
    F = field()
    D, origin = Q.sample(F, VOX, 16, log=lambda *a: None)
    P, quads = Q.surface_nets(D, origin, VOX, relax=4, log=lambda *a: None)
    _, gr = Q._trilinear(D, (P - origin) / VOX)
    Nn = gr / np.maximum(np.linalg.norm(gr, axis=1, keepdims=True), 1e-6)
    keep = P[quads][:, :, 1].max(1) > -0.5
    quads = quads[keep]
    used = np.unique(quads)
    remap = np.full(len(P), -1, dtype=np.int64)
    remap[used] = np.arange(len(used))
    P, Nn, quads = P[used], Nn[used], remap[quads]
    ao = np.zeros(len(P), dtype=np.float32)
    for dist, wt in ((0.3, 0.3), (0.7, 0.35), (1.4, 0.35)):
        v, _ = Q._trilinear(D, (P + Nn * dist - origin) / VOX)
        ao += wt * np.clip(v / dist, 0.0, 1.0)
    P2, ridge = displace(P, Nn)
    col = tones(P, Nn, ridge, ao)
    body = make_object("SsOak__bark", P2, quads, np.concatenate([col, np.ones((len(col), 1), dtype=np.float32)], 1))
    body.data.materials.append(W.make_mat("bark"))
    md = body.modifiers.new("dec", 'DECIMATE')
    md.ratio = min(1.0, 11000.0 / max(W.tris(body), 1))
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.modifier_apply(modifier=md.name)
    print("OAK %d tris" % W.tris(body))
    W.export([body], os.path.join(W.MODELS, "props", "ss_oak.glb"), "oak")
    W.preview([body], "ss_oak", [((9, 12, 4), (0, 0, 4), 34), ((14, 0, 2.5), (0, 0, 3.5), 36), ((30, 30, 8), (0, 0, 4.5), 36)])


asset()
