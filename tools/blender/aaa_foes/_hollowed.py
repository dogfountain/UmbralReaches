"""What the hollowed share (the Wretch, the Gaunt, the Pilgrim; not a kind: no SPEC): a starved trunk and linen bindings
painted in the body's own space for tools/blender/aaa_foe.py's skin(c) hook, the monk's robe taken apart into its parts
and its picture averaged down (fit), and the skin a cloth covers whole taken out from under it (gear)."""
import numpy as np


def starve(c, k=1.0):
    """The cage showing through: ribs that fall away from the breastbone and climb to the spine, the costal arch with
    the belly sunk under it, the breastbone's groove, collarbones with the hollows over them, the shoulder blades'
    edges and the knobs of the spine. k: how deep (1 = the Wretch)."""
    p, P, smooth, fbm = c["p"], c["P"], c["smooth"], c["fbm"]
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    ax = np.abs(x)
    pel, neck, sx = P["pelvis"].z, P["neck_01"].z, abs(P["upperarm_l"].x)
    H = neck - pel
    k = min(k, 1.6)
    zn, zx, zm = pel + 0.86 * H, pel + 0.52 * H, pel + 0.33 * H       # the throat's notch, the breastbone's end, the lowest rib
    trunk = smooth(sx - 0.012, sx - 0.04, ax) * (z > pel) * (z < neck + 0.03)
    cy = float(np.median(y[(ax < sx - 0.04) & (z > zm) & (z < zn)]))
    a = np.arctan2(ax, -(y - cy))                                     # round the trunk: 0 the front, pi the spine
    front, back = smooth(1.75, 1.35, a), smooth(1.75, 2.15, a)
    sp = (zn - zx) / 6.2
    low = np.clip((zn - z) / (zn - zm), 0.0, 1.0)                     # the lower the rib, the further it falls to the flank
    fall = -(0.04 + 0.13 * low) * H * smooth(0.0, 1.15, a) + 0.2 * H * smooth(1.15, np.pi, a)
    arch = zx - (zx - zm) * smooth(0.0, 1.25, a) ** 0.8
    r = 0.5 + 0.5 * np.cos((z + 0.006 * (fbm(p, 11.0, 41.0) - 0.5) - fall - zx) / sp * 2.0 * np.pi)
    cage = trunk * smooth(0.0, 0.012, z - arch) * (1.0 - 0.65 * smooth(zx + 0.25 * (zn - zx), zn, z)) * smooth(zn + 0.01, zn - 0.03, z)
    cage *= 1.0 - front * 0.85 * smooth(0.04, 0.014, ax)              # the breastbone is a plate
    cage *= 1.0 - back * smooth(0.055, 0.025, ax)                     # the spine's own furrow
    cage *= 1.0 - 0.85 * back * smooth(zx - 0.01, zx + 0.05, z) * smooth(0.035, 0.07, ax)     # the blades lie over the upper ribs
    cage *= (1.0 - 0.4 * back) * (0.7 + 0.6 * fbm(p, 8.0, 43.0)) * k
    gap = cage * smooth(0.55, 0.1, r)
    c["height"] += 0.55 * cage * (r ** 1.3 - 0.5)
    c["col"] *= (1.0 - (0.26 * gap - 0.07 * cage * smooth(0.6, 1.0, r)) / max(k, 1.0) ** 0.7)[:, None]     # (deeper is the normal's work)
    c["ao"] *= 1.0 - 0.3 * gap
    # the belly sunk under the arch, its rim standing
    d = arch - z
    under = trunk * front * smooth(pel + 0.02, pel + 0.12, z) * (d > 0.0) * k
    lip = trunk * front * np.exp(-((d + 0.004) / 0.009) ** 2) * smooth(0.02, 0.06, ax) * k
    shade = under * np.exp(-(d / 0.05) ** 2) * (0.35 + 0.65 * smooth(0.0, 0.06, ax))
    c["col"] *= (1.0 - 0.42 * shade + 0.08 * lip)[:, None]
    c["height"] += 0.4 * lip - 0.55 * under * np.exp(-(d / 0.08) ** 2)
    c["ao"] *= 1.0 - 0.4 * shade
    # the breastbone's groove and the pit at its end
    st = trunk * front * np.exp(-(x / 0.007) ** 2) * smooth(zx - 0.01, zx + 0.02, z) * smooth(zn, zn - 0.03, z)
    st = np.maximum(st, 0.4 * trunk * front * np.exp(-(x * x + (z - zx + 0.008) ** 2) / 0.008 ** 2))
    c["col"] *= (1.0 - 0.3 * st * min(k, 1.3))[:, None]
    c["height"] -= 0.35 * st
    # the collarbones, the hollows over and under them
    zc0, x1 = P["clavicle_l"].z + 0.012, sx - 0.015
    t = np.clip((ax - 0.02) / (x1 - 0.02), 0.0, 1.0)
    dz = z - (zc0 + 0.03 * t - 0.012 * np.sin(t * np.pi))
    on = smooth(cy + 0.03, cy - 0.01, y) * (ax > 0.012) * (ax < x1 + 0.02) * min(k, 1.4)
    bone = on * np.exp(-(dz / 0.009) ** 2)
    pit = on * (np.exp(-((dz - 0.026) / 0.015) ** 2) * smooth(0.03, 0.07, ax) + 0.6 * np.exp(-((dz + 0.022) / 0.012) ** 2))
    c["height"] += 0.6 * bone - 0.35 * pit
    c["col"] *= (1.0 + 0.14 * bone - 0.38 * pit)[:, None]
    c["ao"] *= 1.0 - 0.35 * pit
    # the spine: a knob to each vertebra in its furrow
    knob = trunk * back * np.exp(-(x / 0.011) ** 2) * smooth(pel + 0.03, pel + 0.08, z) * (0.5 + 0.5 * np.cos(z / 0.031 * 2.0 * np.pi)) ** 2
    furrow = trunk * back * np.exp(-((ax - 0.024) / 0.011) ** 2) * smooth(pel + 0.03, pel + 0.08, z)
    c["height"] += (0.42 * knob - 0.18 * furrow) * min(k, 1.4)
    c["col"] *= (1.0 + (0.1 * knob - 0.15 * furrow) * min(k, 1.4))[:, None]
    # the shoulder blades: the inner edge up from its lower corner, the hollow beside it
    q0, e = np.array((0.09, zx + 0.03)), np.array((-0.025, zn - 0.05 - zx - 0.03))
    s = np.clip(((ax - q0[0]) * e[0] + (z - q0[1]) * e[1]) / float(e @ e), 0.0, 1.0)
    dd = np.hypot(ax - q0[0] - s * e[0], z - q0[1] - s * e[1])
    inner = ax < q0[0] + s * e[0]
    edge = trunk * back * np.exp(-(dd / 0.017) ** 2) * min(k, 1.4)
    dark = trunk * back * np.exp(-((dd - 0.028) / 0.016) ** 2) * inner * min(k, 1.4)
    c["height"] += 0.35 * edge - 0.2 * dark
    c["col"] *= (1.0 + 0.07 * edge - 0.2 * dark)[:, None]


def bind(c, a, b, t0, t1, colour, seed=0.0, reach=0.075, pitch=0.022):
    """Linen wound round a limb from t0 to t1 of the way between two joints: each turn laps the last (a step in the
    height, a shadow under its edge), a second strip crosses it, the ends follow the winding, worn through in places."""
    p, P, smooth, fbm, noise3 = c["p"], c["P"], c["smooth"], c["fbm"], c["noise3"]
    A, B = np.array(P[a], np.float32), np.array(P[b], np.float32)
    d = B - A
    L = float(np.linalg.norm(d))
    d /= L
    q = p - A
    s = q @ d
    rad = q - s[:, None] * d
    near = np.nonzero((np.linalg.norm(rad, axis=1) < reach) & (s > (t0 - 0.15) * L) & (s < (t1 + 0.15) * L))[0]
    if not len(near):
        return
    q, s, rad = p[near], s[near], rad[near]
    e1 = np.cross(d, (0.0, 1.0, 0.0))
    e1 /= np.linalg.norm(e1)
    th = np.arctan2(rad @ np.cross(d, e1), rad @ e1) / (2.0 * np.pi)
    wob = 0.22 * (fbm(q, 14.0, seed) - 0.5) + 0.1 * (noise3(q, 160.0, seed + 1.0) - 0.5)
    h = s / pitch + th + wob                                           # the winding: one turn to a pitch
    v = h - np.floor(h)
    m = smooth(t0 * L / pitch, t0 * L / pitch + 0.06, h) * smooth(t1 * L / pitch, t1 * L / pitch - 0.06, h)
    m *= 1.0 - smooth(0.7, 0.74, fbm(q, 11.0, seed + 3.0))             # worn through
    h2 = s / (pitch * 1.9) - th + 0.3 + wob                            # the strip that crosses it
    v2 = h2 - np.floor(h2)
    over = (v2 < 0.42) * smooth(t0 + 0.04, t0 + 0.07, s / L) * smooth(t1 - 0.04, t1 - 0.07, s / L) * (fbm(q, 6.0, seed + 6.0) > 0.4)
    m = np.maximum(m, over)
    edge = np.where(over > 0.0, np.minimum(v2, 0.42 - v2) / 0.42, np.minimum(v, 1.0 - v) * 1.0)
    lap = np.where(over > 0.0, 0.85 + 0.15 * v2 / 0.42, 0.35 + 0.4 * v)
    grain = noise3(q, 650.0, seed + 2.0)
    lin = np.array(colour, np.float32) * (0.62 + 0.6 * fbm(q, 16.0, seed + 5.0))[:, None] * (0.82 + 0.36 * grain)[:, None]
    old = smooth(0.56, 0.7, fbm(q, 9.0, seed + 8.0))[:, None] * 0.7    # old blood, gone brown
    lin = lin * (1.0 - old) + np.array((0.17, 0.09, 0.07), np.float32) * old
    lin *= (0.78 + 0.34 * np.where(over > 0.0, v2 / 0.42, v))[:, None]   # each turn lit to its upper edge
    lin *= (1.0 - 0.7 * np.exp(-(edge / 0.13) ** 2))[:, None]           # each edge's shadow and grime
    lin *= (0.72 + 0.28 * smooth(0.0, 0.3, q[:, 2]))[:, None]           # the road's dirt on what is low
    mm = m[:, None]
    c["col"][near] = c["col"][near] * (1.0 - mm) + lin * mm
    c["height"][near] = c["height"][near] * (1.0 - 0.7 * m) + m * (lap + 0.12 * (grain - 0.5))
    c["rough"][near] = c["rough"][near] * (1.0 - m) + 0.92 * m
    c["ao"][near] *= 1.0 - 0.35 * m * np.exp(-(edge / 0.09) ** 2)
    c["glow"][near] *= 1.0 - m


def keep(o, want, top=None):
    """Only the loose parts `want(lo, hi)` picks stay (lo, hi: a part's corners; MakeHuman's robe is a body, a cape, two
    sleeves and a rope, each a part of its own), and of those nothing above `top`."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(o.data)
    left, gone = set(bm.verts), []
    while left:
        part, stack = set(), [left.pop()]
        while stack:
            v = stack.pop()
            part.add(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w in left:
                    left.discard(w)
                    stack.append(w)
        co = np.array([v.co[:] for v in part])
        if not want(co.min(0), co.max(0)):
            gone += part
    bmesh.ops.delete(bm, geom=gone, context="VERTS")
    if top is not None:                                               # a level cut (whole faces taken left a stair of them)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0.0, 0.0, top), plane_no=(0.0, 0.0, 1.0),
                               clear_outer=True)
    bm.to_mesh(o.data)
    bm.free()


def soften(o, floor=-1.0, size=1024):
    """The asset's pictures averaged down to what the painter takes of them (aaa_foe.boxed takes texels as they stand: of
    a whole robe's 4096 picture one in four each way, and the weave it stepped over came out as moire blocks across the
    cloth). `floor`: the height the piece is cropped at afterwards (what is under it does not count)."""
    me = o.data
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    vi = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", vi)
    uv = uv.reshape(-1, 2)[np.array([v.co.z for v in me.vertices])[vi] > floor]
    span = float((uv.max(0) - uv.min(0)).max())
    mat = me.materials[0] = me.materials[0].copy()
    for n in mat.node_tree.nodes:
        if n.type == "TEX_IMAGE" and n.image and n.image.size[0] * span > size * 1.5:
            n.image = n.image.copy()
            n.image.scale(*[max(size, int(size / span))] * 2)


def fill_pinholes(o, most=40):
    """A cloth's tear (aaa_foe.paint_cloth: alpha) leaves specks of a few texels in the weave, pinholes through which a
    stride shows the far side or the sky: each transparent island of `most` texels or fewer, shut in by cloth, is cloth
    (the colour under a hole is the cloth's already: only its alpha was cut)."""
    img = next(n.image for n in o.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and "albedo" in n.image.name)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    hole = px[..., 3] < 0.5
    seen = np.zeros_like(hole)
    shut = 0
    for y, x in np.argwhere(hole):
        if seen[y, x]:
            continue
        seen[y, x] = True
        island, todo, edge = [], [(y, x)], False
        while todo:
            cy, cx = todo.pop()
            island.append((cy, cx))
            for ny, nx in ((cy + 1, cx), (cy - 1, cx), (cy, cx + 1), (cy, cx - 1)):
                if not (0 <= ny < h and 0 <= nx < w):
                    edge = True
                elif hole[ny, nx] and not seen[ny, nx]:
                    seen[ny, nx] = True
                    todo.append((ny, nx))
        if len(island) <= most and not edge:
            for iy, ix in island:
                px[iy, ix, 3] = 1.0
            shut += 1
    img.pixels.foreach_set(px.reshape(-1))
    img.pack()
    print("FOE pinholes shut in %s: %d" % (o.name, shut))


def unseen(body, names, under, whole=True):
    """The skin a whole cloth covers is not there to poke through it at a stride: the faces whose every vertex (any
    vertex, with `whole` off) hangs mostly on one of `names` (the rig's bones as the game names them) and stands where
    `under(co)` says the cloth is."""
    import bmesh
    ids = {body.vertex_groups[n].index for n in names if n in body.vertex_groups}
    top = {v.index: max(v.groups, key=lambda g: g.weight).group for v in body.data.vertices if v.groups}
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.delete(bm, context="FACES", geom=[f for f in bm.faces if (all if whole else any)(
        top.get(v.index) in ids and under(v.co) for v in f.verts)])
    bm.to_mesh(body.data)
    bm.free()
