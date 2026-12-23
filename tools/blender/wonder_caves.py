"""THE CAVES (core/world/realm/wonders/r39/caves.gd), sculpted. The seven caves' rooms, doorways and ceilings were ~14k triangles of
OssKit boxes each (flat slabs and straight walls). Now each cave's interior is ONE cavity sculpt in the manner of wonder_sleeper.py /
wonder_hollow_king.py (quad_sdf: the three chambers and their passages as smooth unions of rounded boxes and ellipsoids, side pockets
in the walls, stalactites and stalagmites and rubble heaps subtracted back into the volume, surface nets, the rock's crumple as
displacement, the wet and the moss and the occlusion in the vertex colour, decimated), meshed as the cavity's own wall (the faces look
into the room: no outside), with its own collision (the decimated copy). Plus the MOUTH: a rock outcrop with a real arch over the
stair's head, replacing the two kit boulders.

  tools/blender/run.sh wonder_caves.py -- [--only 0,1,mouth] [--preview DIR]

  art/models/wonder_cave_<0..6>.glb  Cave<i>__rock + Cave<i>-colonly. Cave frame (the kit's DungeonKit u / y / v): x across, y up from the
                                     floor (y = 0 is the kit's floor top; the sculpt's floor is cut away: the kit keeps the floor slabs),
                                     z along the cave from the stair's foot. Rooms: front (u +-4.5, v 0..9, 4.4 high), middle (+-8, 9.8..25,
                                     5.6), deep (+-5.5, 25.8..36, 5.2); doorways 3.0 wide, 3.4 high at v 9.4 and 25.4 and (the stair's
                                     arrival, open to the stair) at v -0.45. Symmetric in x (the game turns it by Basis(-side, up, fwd)).
  art/models/wonder_cave_mouth.glb   CaveMouth__rock + CaveMouth-colonly: the outcrop round the stair's head: x across, y up from the
                                     surface at the stair's top, z along the stair (fwd); arch 4.6 wide, 3.8 high; its base reaches y -4.2.
"""
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import quad_sdf as Q
import r37_west as W

VOX = 0.25
STAIR_V = -0.45                 # the cave's rock ends here: the kit's stair walls and lintel stand round the way in from there on
ROOMS = [(-4.5, 4.5, 0.0, 9.0, 4.4), (-8.0, 8.0, 9.8, 25.0, 5.6), (-5.5, 5.5, 25.8, 36.0, 5.2)]
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = args[args.index("--only") + 1].split(",") if "--only" in args else []


def P3(x, y, z):
    return np.array([x, y, z], dtype=np.float32)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a + 1e-9), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def cavity(i):
    import random
    rr = random.Random(700 + i)
    F = Q.Field()
    for (u0, u1, v0, v1, h) in ROOMS:
        cu, cv = (u0 + u1) / 2, (v0 + v1) / 2
        hu, hv = (u1 - u0) / 2, (v1 - v0) / 2
        F.add(Q.Box((cu, h / 2 - 1.0, cv), (hu, h / 2 + 1.0, hv), 1.9), 0.9, "room")
        # a lifted vault over the middle and a few domes
        F.add(Q.Ell((cu, h - 0.2, cv), (hu * 0.7, 1.3, hv * 0.7)), 1.2, "room")
        for _ in range(3):
            F.add(Q.Ell((cu + rr.uniform(-hu * 0.6, hu * 0.6), h - 0.1, rr.uniform(v0 + 1.5, v1 - 1.5)), (rr.uniform(1.0, 2.2), rr.uniform(0.7, 1.4), rr.uniform(1.0, 2.2))), 0.8, "room")
        # pockets off the walls (beyond the kit's old box walls: nobody stands in them)
        for _ in range(5):
            side = rr.choice((-1.0, 1.0))
            F.add(Q.Ell((side * (hu + rr.uniform(0.2, 1.2)) + cu, rr.uniform(1.0, h - 1.0), rr.uniform(v0 + 1.5, v1 - 1.5)), (rr.uniform(1.0, 2.4), rr.uniform(0.9, 2.2), rr.uniform(1.2, 2.6))), 0.9, "pocket")
    # the doorways between the chambers and the stair's arrival
    for v in (9.4, 25.4):
        F.add(Q.Box((0.0, 1.75, v), (1.5, 1.75, 1.3), 0.5), 0.5, "door")
    F.add(Q.Box((0.0, 1.7, -0.5), (1.5, 1.7, 1.0), 0.5), 0.4, "door")
    # solids put back: the floor is cut flat under the kit's, then the stalactites, stalagmites, pillars and the rubble heaps
    F.sub(Q.Box((0.0, -3.05, 18.0), (30.0, 3.0, 30.0), 0.0), 0.0)
    for (u0, u1, v0, v1, h) in ROOMS:
        for _ in range(16):
            u = rr.uniform(u0 + 0.8, u1 - 0.8)
            v = rr.uniform(v0 + 0.8, v1 - 0.8)
            if abs(u) < 1.6 and (v < v0 + 2.5 or v > v1 - 2.5):
                continue                                              # the doorways stay clear
            ln = rr.uniform(0.7, 3.2)
            # (rooted 2.6 m up, into the vault and the domes: from h + 0.8 the ones under a dome hung free, 1 Dec)
            F.sub(Q.RoundCone(P3(u, h + 2.6, v), P3(u + rr.uniform(-0.12, 0.12), h - ln, v + rr.uniform(-0.12, 0.12)), 0.26 + 0.16 * ln, 0.04), 0.3)
        for _ in range(5):
            u = rr.choice((-1.0, 1.0)) * rr.uniform((u1 - u0) / 2 - 2.6, (u1 - u0) / 2 - 0.9) + (u0 + u1) / 2
            v = rr.uniform(v0 + 1.0, v1 - 1.0)
            ln = rr.uniform(0.5, 1.5)
            F.sub(Q.RoundCone(P3(u, -0.3, v), P3(u, ln, v), 0.3 + 0.1 * ln, 0.05), 0.2)
        for _ in range(4):                                            # rubble heaps against the walls
            u = rr.choice((-1.0, 1.0)) * ((u1 - u0) / 2 - rr.uniform(0.3, 1.0)) + (u0 + u1) / 2
            v = rr.uniform(v0 + 0.8, v1 - 0.8)
            F.sub(Q.Ell((u, 0.0, v), (rr.uniform(0.6, 1.3), rr.uniform(0.3, 0.55), rr.uniform(0.6, 1.2))), 0.2)
    # pillars where a chamber meets a passage in the middle room (stalactite met stalagmite)
    if i in (0, 4, 6):
        for sx in (-1.0, 1.0):
            F.sub(Q.RoundCone(P3(sx * 5.4, 0.0, 17.0), P3(sx * 5.4, 5.8, 17.0), 0.7, 0.55), 0.4)
    return F


def mouth():
    """A rock face: a slab of layered stone (rounded boxes stepped back, a sloping top) with the opening cut into it, a buried base."""
    F = Q.Field()
    for s in (-1.0, 1.0):
        F.add(Q.Box((s * 5.6, 2.6, 0.6), (3.0, 3.8, 3.4), 1.2), 1.0, "rock")
        F.add(Q.Box((s * 6.6, 1.2, 1.6), (2.6, 2.6, 2.8), 1.0), 1.0, "rock")
        F.add(Q.Box((s * 3.2, 3.0, -0.2), (1.9, 3.6, 2.3), 0.9), 0.8, "rock")
        F.add(Q.RoundCone(P3(s * 4.4, 4.8, -0.6), P3(s * 7.4, 3.6, 2.2), 1.5, 1.2), 0.9, "rock")        # a shoulder falling away
    F.add(Q.Box((0.0, 5.7, 0.2), (4.6, 1.3, 3.0), 0.9), 0.8, "rock")                                    # the brow over the opening
    # the buried base: to 4.5 m under the stair's head, for the hillside falls up to 3.2 m across the outcrop and the stair's cut
    # sinks the land under its back feet (it was sawn off flat at the head's height and hung in the air on the low side)
    F.add(Q.Box((0.0, -1.5, 0.8), (9.0, 3.0, 4.2), 1.0), 1.0, "rock")
    # the opening, cut longer than the base at both ends (it stopped 0.1 short: a sliver of rock hung across the stair)
    F.sub(Q.Box((0.0, 1.9, 0.4), (2.3, 2.0, 7.0), 0.7), 0.5)
    F.sub(Q.Ell((0.0, 3.5, 0.4), (2.3, 1.2, 4.5)), 0.5)
    # under it the stair goes down between its own walls and the forecourt lies in front: no rock between them
    F.sub(Q.Box((0.0, -3.0, 0.4), (2.1, 4.0, 7.0), 0.0), 0.0)
    return F


def strata(P, period=1.1):
    """Layered rock: a warped height coordinate, a terrace profile per layer (a ledge, then a recess under the next layer), bands of different thickness."""
    warp = 1.4 * (Q.fbm(P, 0.07, 3, 51) - 0.5) + 0.35 * (Q.fbm(P, 0.3, 2, 53) - 0.5)
    th = 1.0 + 0.45 * (Q.fbm(np.stack([P[:, 0] * 0.0, P[:, 1] * 0.1, P[:, 2] * 0.0], 1), 1.0, 2, 55) - 0.5) * 2.0
    s = (P[:, 1] + warp * 2.0) / (period * th)
    f = s - np.floor(s)
    ledge = smooth(0.0, 0.12, f) - smooth(0.72, 0.92, f)               # the shelf of a layer, the undercut beneath the next
    return ledge, np.floor(s), f


def displace(P, N, amp, floor_y):
    """Big smooth masses (low-frequency noise), strata that step the walls into ledges and undercuts, vertical erosion runnels, a few sharp
    breaks; cellular noise only low on the walls, where breakdown blocks lie."""
    big = (Q.fbm(P, 0.06, 4, 11) - 0.5) * 2.0
    mid = (Q.fbm(P, 0.2, 3, 13) - 0.5) * 2.0
    led, _, _ = strata(P)
    runnel = 1.0 - np.abs(2.0 * Q.fbm(P * np.array([1.0, 0.12, 1.0], dtype=np.float32), 1.6, 3, 57) - 1.0)
    runnel = runnel ** 3
    g1, g2 = Q.voronoi(P * np.array([1.0, 1.3, 1.0], dtype=np.float32), 0.45, 31)
    low = 1.0 - smooth(0.4, 2.6, P[:, 1])
    block = (smooth(0.04, 0.2, g2 - g1) - 1.0) * low                     # breakdown joints, only near the floor
    brk = np.clip((Q.fbm(P, 0.09, 2, 59) - 0.62) * 8.0, 0.0, 1.0)         # a few clean breaks: a plane shaved off the mass
    wallish = np.where(P[:, 1] > floor_y + 0.1, smooth(floor_y + 0.1, floor_y + 0.7, P[:, 1]), 0.0)
    dn = amp * (0.9 * big + 0.25 * mid) + 0.34 * (led - 0.35) - 0.22 * runnel + 0.3 * block - 0.35 * brk
    return P + N * (dn * wallish)[:, None]


def front(P, P2):
    """The first chamber's front wall kept inside the room (v > 0.05): it wandered up to 1.2 m past it, and the kit's stair walls and
    jambs that stand there came through as flat panels each side of the door. Squeezed, so the relief stays; the stair's own arrival
    (|u| < 1.5, under the lintel) is left as it is."""
    out = P2.copy()
    z = P2[:, 2]
    squeezed = 0.05 + 0.45 * np.exp((np.minimum(z, 0.5) - 0.5) / 0.45)
    k = np.maximum(smooth(1.55, 1.95, np.abs(P[:, 0])), smooth(3.4, 3.8, P[:, 1]))
    out[:, 2] = np.where(z < 0.5, z + (squeezed - z) * k, z)
    return out


def tones(P, N, ao, moss_k, wet_k):
    y = P[:, 1]
    led, lay, f = strata(P)
    band = 0.9 + 0.2 * np.sin(lay * 2.1 + 0.7 * np.sin(lay * 0.9))             # layers of different tone
    v = band * (0.92 + 0.14 * Q.fbm(P, 0.2, 3, 21)) * (0.9 + 0.2 * smooth(0.0, 0.2, f) * smooth(0.0, 0.3, 1.0 - f))
    col = np.stack([v * 0.97, v * 1.0, v * 1.06], 1)
    # rust and iron staining running down in streaks, flowstone sheets pale and wet
    rust = smooth(0.58, 0.74, Q.fbm(P * np.array([1.0, 0.14, 1.0], dtype=np.float32), 1.5, 3, 61))
    col = col * (1.0 - 0.35 * rust[:, None]) + np.array([0.55, 0.38, 0.26], dtype=np.float32) * (0.3 * rust)[:, None]
    flow = smooth(0.6, 0.72, Q.fbm(P * np.array([1.0, 0.1, 1.0], dtype=np.float32), 1.1, 3, 63)) * np.clip(1.0 - np.abs(N[:, 1]), 0.0, 1.0)
    col = col * (1.0 - flow[:, None] * 0.7) + np.array([1.05, 1.03, 0.96], dtype=np.float32) * (flow * 0.7)[:, None]
    low = 1.0 - smooth(0.0, 2.4, y)
    wet = np.clip(low * (0.5 + 0.5 * Q.fbm(P, 0.3, 2, 27)) * wet_k, 0.0, 1.0)
    col *= (1.0 - 0.5 * wet)[:, None]
    up = np.clip(-N[:, 1] * 1.3, 0.0, 1.0)
    moss = np.clip(Q.fbm(P, 0.25, 3, 29) - 0.4, 0.0, 1.0) * 2.8 * (0.3 + 0.7 * up) * moss_k * (0.4 + 0.6 * low)
    moss = np.clip(moss, 0.0, 0.8)
    col = col * (1.0 - moss[:, None]) + np.array([0.28, 0.46, 0.22], dtype=np.float32) * moss[:, None]
    col *= (0.45 + 0.55 * ao)[:, None]
    return np.clip(col, 0.0, 1.4).astype(np.float32)


def make_object(name, Pg, quads, rgba=None):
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
    if rgba is not None:
        ca = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
        ca.data.foreach_set("color", rgba.astype(np.float32).ravel())
        me.color_attributes.active_color = ca
        me.color_attributes.render_color_index = 0
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def decimate(ob, target):
    cur = W.tris(ob)
    if cur <= target:
        return
    md = ob.modifiers.new("dec", 'DECIMATE')
    md.ratio = target / float(cur)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    bpy.ops.object.modifier_apply(modifier=md.name)
    ob.select_set(False)


def _qnorm(P, quads):
    q = P[quads]
    n = np.cross(q[:, 2] - q[:, 0], q[:, 3] - q[:, 1])
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def unfold(P, P2, quads, rounds=12):
    """The displacement's ledges and breaks folded the wall over itself in places (2 Dec, the model review: magenta slivers along the
    strata from inside, a face turned to the rock): every face the push turned more than ~60 degrees from the undisplaced one has its
    corners' push halved, round by round, until none is left."""
    n0 = _qnorm(P, quads)
    P2 = P2.copy()
    for _ in range(rounds):
        bad = np.einsum("ij,ij->i", n0, _qnorm(P2, quads)) < 0.5
        if not bad.any():
            break
        vs = np.unique(quads[bad])
        # the ring round a fold too, so the halved corners do not just fold their neighbours instead
        ring = np.unique(quads[np.isin(quads, vs).any(1)])
        P2[ring] = P[ring] + (P2[ring] - P[ring]) * 0.5
    return P2


def drop_crumbs(ob, keep=12):
    """Pieces of a handful of faces the decimation left loose (single triangles doubled back on themselves): gone."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    # a quad the decimation folded flat onto itself: its two triangles coincide (a fin with no inside); gone with its twin
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    twins = {}
    for f in bm.faces:
        twins.setdefault(tuple(sorted(tuple(round(c, 3) for c in v.co) for v in f.verts)), []).append(f)
    flat = [f for fs in twins.values() if len(fs) > 1 for f in fs]
    flat += [f for f in bm.faces if f.calc_area() < 1e-7 and f not in flat]
    if flat:
        bmesh.ops.delete(bm, geom=flat, context='FACES')
    bm.faces.ensure_lookup_table()
    bm.faces.index_update()
    seen, dead = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        st, isl = [f], []
        seen.add(f.index)
        while st:
            g = st.pop()
            isl.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        st.append(h)
        if len(isl) < keep:
            dead += isl
    if dead:
        bmesh.ops.delete(bm, geom=dead, context='FACES')
    bm.to_mesh(ob.data)
    ob.data.update()
    bm.free()


def occlusion(D, origin, P, N):
    acc = np.zeros(len(P), dtype=np.float32)
    for dist, wt in ((0.4, 0.3), (1.0, 0.35), (2.0, 0.35)):
        v, _ = Q._trilinear(D, (P + N * dist - origin) / VOX)
        acc += wt * np.clip(v / dist, 0.0, 1.0)
    return acc


def one(name, F, amp, floor_cut, flip, target, col_target, moss_k=0.5, wet_k=1.0):
    D, origin = Q.sample(F, VOX, 16, log=lambda *a: None)
    P, quads = Q.surface_nets(D, origin, VOX, relax=4, log=lambda *a: None)
    _, gr = Q._trilinear(D, (P - origin) / VOX)
    N = gr / np.maximum(np.linalg.norm(gr, axis=1, keepdims=True), 1e-6)
    if floor_cut is not None and not flip:                         # the mouth: drop the base's underside, deep in the ground
        keep = P[quads][:, :, 1].max(1) > floor_cut
        quads = quads[keep]
    if flip:                                                       # a cave: the stair's arrival is open, not a closed box of air
        # (its end face turned to the room like every other wall: drawn and solid from inside, so whoever came down could not leave)
        mid = P[quads].mean(1)
        quads = quads[(mid[:, 2] > STAIR_V) | (np.abs(mid[:, 0]) > 2.0)]
    # (a cave keeps its floor, 1 Dec, the model eye review: cut at the kit's floor it left a fringe of open slivers round every
    # room, holes to the void where a pocket ran past the kit's slabs, and the stalagmites and heaps standing on nothing; it is
    # pressed down under the slabs' top below, so the kit's floor still draws over it)
    used = np.unique(quads)
    remap = np.full(len(P), -1, dtype=np.int64)
    remap[used] = np.arange(len(used))
    P, N, quads = P[used], N[used], remap[quads]
    if flip:                                                       # the cavity's wall faces into the room
        quads = quads[:, ::-1]
        N = -N
    ao = occlusion(D, origin, P, N * (-1.0 if flip else 1.0)) if True else None
    P2 = displace(P, N, amp, floor_cut if floor_cut is not None else -9.0)
    if flip and floor_cut is not None:
        low = P[:, 1] <= floor_cut
        P2[low, 1] = np.minimum(P2[low, 1], -0.06)
        P = P.copy()
        P[low, 1] = np.minimum(P[low, 1], -0.06)
    if flip:
        P, P2 = front(P, P), front(P, P2)
    P2 = unfold(P, P2, quads)
    col = tones(P, N, ao, moss_k, wet_k)
    rgba = np.concatenate([col, np.ones((len(col), 1), dtype=np.float32)], 1)
    body = make_object(name + "__rock", P2, quads, rgba)
    body.data.materials.append(W.make_mat("rock"))
    col_ob = make_object(name + "-colonly", P, quads)
    decimate(body, target)
    decimate(col_ob, col_target)
    drop_crumbs(body)
    print("CAVE %s: %d tris (render), %d (collision)" % (name, W.tris(body), W.tris(col_ob)))
    return [body, col_ob]


def asset(key):
    W.reset()
    if key == "mouth":
        objs = one("CaveMouth", mouth(), 1.1, -4.2, False, 6500, 2000, 0.4, 0.0)
        path = "wonder_cave_mouth.glb"
        views = [((9, 20, 6), (0, 0, 2.5), 36), ((0, 14, 2.5), (0, 0, 2.5), 40), ((40, 40, 16), (0, 0, 3), 40), ((-14, -12, 7), (0, 0, 2.5), 36)]
    else:
        i = int(key)
        objs = one("Cave%d" % i, cavity(i), 0.9, 0.03, True, 14000, 5000, 1.0 if i in (1, 6) else 0.35, 1.0 if i in (3,) else 0.6)
        path = "wonder_cave_%d.glb" % i
        views = [((0, -3, 1.7), (0, -17, 2.4), 34), ((0, -11, 1.7), (0, -30, 2.2), 34), ((0, -34, 1.7), (0, -14, 2.4), 34), ((2, -17, 2.0), (-8, -20, 3.0), 34)]
    W.export(objs, os.path.join(W.MODELS, path), key)
    W.preview(objs, "cave_%s" % key, views)


for k in (ONLY or ["0", "1", "2", "3", "4", "5", "6", "mouth"]):
    asset(k)
