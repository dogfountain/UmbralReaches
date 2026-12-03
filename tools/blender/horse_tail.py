"""The horses' tails: hair cards round the tail's own bones, written straight into art/models/horse_<breed>.glb.

  python3 tools/blender/horse_tail.py [--breed palfrey ...] [--no-tex]        (every breed when none is named)

The tail was 40 wide opaque ribbons, every one facing the same way (their width across the horse), in the mane's flat
colour: from behind a flat black sheet, from the side nothing (Luke, 2 Dec). It is now a volume:
  - cards round the line of the tail's bones (tail0..tail3 and the tip), each a ribbon three vertices wide and cupped
    outward, lying along the tail's surface like a barrel's staves, two shells of them inside it, and fins standing across
    the shells, so no direction looks at edges only. The hair of the dock's top and sides is rooted in the croup and lies
    on the body's own dock, a second short layer over it: it grows out of the rump, no card's end shows and the dock is
    covered from above and behind. Fullest half way down, thin at the end.
  - a mask (art/textures/horse_tail_strands.png, one for every breed: alpha = locks and fine hairs that end at their own
    lengths, r = each lock's own shade) cuts the ribbons into hair; core/world/mount/horse_tail.gdshader draws it, in the
    breed's own hair colours (TEXCOORD_0 is the same strip of the breed's atlas the mane's locks use).
  - NORMAL leans out from the tail's own axis, the same on both faces: the tail shades as one round body, not card by card.
    TANGENT runs across each card (the mask's own x), written here: the importer's, made from the atlas strip's narrow
    UVs, turned over from vertex to vertex and the light broke on the triangles.
  - COLOR: r how open to the light (its skin 1, its core and the side against the horse less), g how far down the strand, b the card's own phase, a 1 a
    card along its shell (its face is its NORMAL's), 0 one across it (its face is its TANGENT's): the shader thins a card
    seen along itself by that face.
  - weights down tail0..tail3 (horse_rig.gd's spring chain swings it); the roots on the hips, with the dock they grow from.
The cards are a mesh of their own ("horse_tail", the same skin as "horse") so a material of their own can draw them and
no reduction touches them (reduce_lib.KEEP). The old ribbons (every vertex of "horse" weighed to a tail bone) are removed.
Pure Python (glb_splice's reader and writer): no Blender. tools/blender/horse_build.py calls splice() after its export.
"""
import math
import os
import random
import struct
import sys
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glb_splice as G  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
## how full and long each breed's tail is (the garron's and the fen pony's are heavy, the palfrey's fine) and its seed
BREEDS = {"palfrey": (1.0, 3), "garron": (1.25, 5), "fenpony": (1.35, 9), "draught": (1.1, 7)}
TAIL_BONES = ("tail0", "tail1", "tail2", "tail3")
ROWS = 10                 # vertex rows down a card
SLICES = 8                # card strips across the mask
ATLAS_HAIR = 0.8          # the breed atlas's hair strip begins here (horse_build.py)
## the tail's half width (across the horse) and half depth (fore and aft) down its length (0 the dock's root .. 1 the tip;
## before 0 it runs on into the croup), metres on a palfrey. Over the dock it stands a finger clear of the body's own dock
## (a 5.5 cm stub, horse_kit.spine_flesh_into) all round: the hair lies ON the dock, from the rump it grows out of, and the
## stub never shows through it; in the croup it is thinner than the dock, so each card comes up through the rump's skin
## at its own place round the dock's root and its own end stays inside. Fullest half way down, a thin end.
SECTION = ((-0.12, 0.034, 0.028), (-0.05, 0.052, 0.050), (0.0, 0.068, 0.067), (0.14, 0.070, 0.067), (0.30, 0.084, 0.068),
           (0.50, 0.098, 0.074), (0.70, 0.086, 0.064), (0.88, 0.056, 0.044), (1.0, 0.024, 0.022))
CROUP = (0.0, 0.010, -0.100)     # from tail0 to where the dock leaves the croup (a palfrey's metres): the hair's roots run on into it


def _add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def _sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _mul(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def _len(a):
    return math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])


def _norm(a):
    n = _len(a) or 1.0
    return (a[0] / n, a[1] / n, a[2] / n)


def _cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def _smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def _lerp_keys(keys, t):
    for i in range(len(keys) - 1):
        if t <= keys[i + 1][0]:
            u = (t - keys[i][0]) / (keys[i + 1][0] - keys[i][0])
            u = u * u * (3.0 - 2.0 * u)
            return tuple(keys[i][k] + (keys[i + 1][k] - keys[i][k]) * u for k in range(1, len(keys[i])))
    return tuple(keys[-1][1:])


class Guide:
    """The line of the tail: a Catmull-Rom through the tail bones' joints and the tip, by length (0 .. 1); before 0 it runs
    straight on into the croup, along the body's own dock. Over the dock it keeps to the dock's axis (the bones' joints stand
    a little off it: tail0 above, tail1 under), so a shell round it clears the dock all round."""

    def __init__(self, joints, size=1.0):
        tip = _add(joints[3], _add(_sub(joints[3], joints[2]), (0.0, 0.0, -0.04 * _len(_sub(joints[3], joints[2])) / 0.32)))
        j0 = _add(joints[0], (0.0, -0.012 * size, 0.0))
        j1 = _add(joints[1], (0.0, 0.028 * size, 0.004 * size))
        self.lead = _norm(_sub(_add(joints[0], _mul(CROUP, size)), j0))        # from the dock's root on into the croup
        self.pts = [_add(j0, _mul(self.lead, _len(_sub(j1, j0)))), j0, j1, joints[2], joints[3], tip, _add(tip, _sub(tip, joints[3]))]
        seg = [_len(_sub(self.pts[i + 1], self.pts[i])) for i in range(1, 5)]
        self.length = sum(seg)
        self.knots = [0.0]
        for s in seg:
            self.knots.append(self.knots[-1] + s / self.length)

    def at(self, t):
        if t < 0.0:
            return _add(self.pts[1], _mul(self.lead, -t * self.length))
        t = min(1.0, t)
        i = 0
        while i < 3 and t > self.knots[i + 1]:
            i += 1
        u = (t - self.knots[i]) / (self.knots[i + 1] - self.knots[i])
        p0, p1, p2, p3 = self.pts[i], self.pts[i + 1], self.pts[i + 2], self.pts[i + 3]
        return tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * u + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * u * u
                            + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * u ** 3) for k in range(3))

    def frame(self, t):
        """-> (the point, the way down the tail, the way out behind it): with x, the horse's own right, the section's axes."""
        a, b = self.at(t - 0.01), self.at(t + 0.01)
        tan = _norm(_sub(b, a))
        return self.at(t), tan, _norm(_cross(tan, (1.0, 0.0, 0.0)))

    def weights(self, t, skin_index):
        """Bone weights at t: each tail bone from its own joint to the next, eased over the joints; -> ((joint, weight) x 4)."""
        w = [0.0, 0.0, 0.0, 0.0]
        for b in range(4):
            lo, hi = self.knots[b], self.knots[b + 1]
            w[b] = _smooth(lo - 0.05, lo + 0.05, t) * (1.0 - _smooth(hi - 0.05, hi + 0.05, t)) if b < 3 else _smooth(lo - 0.05, lo + 0.05, t)
        if t < self.knots[1]:
            w[0] = max(w[0], 1.0 - sum(w[1:]))
        if t < 0.0:
            w = [1.0, 0.0, 0.0, 0.0]
        s = sum(w) or 1.0
        return [(skin_index[TAIL_BONES[b]], w[b] / s) for b in range(4)]


def cards(joints, size, vol, seed, skin_index):
    """-> {pos, nrm, uv, uv2, col, jnt, wgt, idx}: the tail's cards for a horse whose tail joints are `joints` (Godot
    metres: x right, y up, z aft), `size` its withers over a palfrey's."""
    rng = random.Random(seed * 7919 + 17)
    g = Guide(joints, size)
    full = math.sqrt(vol) * size                       # (a heavy tail is fuller; its length is its bones')
    out = dict(pos=[], nrm=[], tan=[], uv=[], uv2=[], col=[], jnt=[], wgt=[], idx=[])
    # (how far out from the tail's axis, how many, a card's half width, its kind). SKIN: the tail's own surface, cards lying
    # along it like a barrel's staves, neighbours a little in and out by turns so they lie over one another and do not
    # cross. Those on the dock's top and sides are rooted in the croup, before the dock: their first rows are inside the
    # rump, so the hair comes out of the rump round the dock and no card's end is ever seen (they began ON the dock, a ring
    # of cut ends with the dock's bare stub through its middle: from above and behind a squared block with a hole in it).
    # THATCH: short cards over the dock's top and the tail's first third, a second layer where the eye looks down on it.
    # MID, CORE: two shells inside, under the dock's end and down. FIN: cards standing across the shells from near the axis
    # to just inside the skin, from under the dock's end down, so a view along a stave's own face looks at a fin's (they
    # never pass the skin: a fin through it is a dark triangle on the tail).
    kinds = ((1.0, 13, 0.047, "skin"), (1.07, 9, 0.046, "thatch"), (0.64, 9, 0.042, "mid"), (0.3, 4, 0.036, "core"), (0.0, 7, 0.0, "fin"))
    for shell, count, wide, kind in kinds:
        fin = kind == "fin"
        for k in range(count):
            if kind == "thatch":
                phi = -1.25 + 2.5 * (k + rng.uniform(-0.2, 0.2)) / (count - 1.0)       # over the top, side to side
            else:
                phi = math.tau * (k + rng.uniform(-0.3, 0.3)) / count + shell * 2.1 + (0.45 if fin else 0.0)
            away = abs(math.atan2(math.sin(phi), math.cos(phi)))      # 0 behind (over) the tail .. pi under it, against the legs
            if kind == "thatch":
                t0, t1 = rng.uniform(-0.11, -0.06), rng.uniform(0.2, 0.6)
            elif kind == "skin" and away < 1.9:
                t0, t1 = rng.uniform(-0.11, -0.04), min(1.0, rng.choice((1.0, 1.0, 0.94, 0.88, 0.8)))
            else:
                # under the dock, and inside the tail: from the dock's end down (the dock's own underside is bare, as a horse's is)
                t0 = (0.15 if kind == "skin" else 0.13) + rng.uniform(0.0, 0.08) + 0.06 * _smooth(1.9, 2.9, away)
                t1 = min(1.0, rng.choice((1.0, 1.0, 0.94, 0.88, 0.8)) * (0.9 + 0.1 * min(shell, 1.0)))
            at = (0.25, 0.585, 0.92) if fin else (shell * (1.0 if k % 2 == 0 else 0.93),) * 3      # each column's own shell
            # where it comes up through the rump: the middle of the dock's top a little before its sides (a rounded hairline),
            # each card a little before or after its neighbours
            up = (0.006 * _smooth(1.2, 0.0, away) + rng.uniform(-0.007, 0.006)) * full
            half = wide * full * rng.uniform(0.85, 1.15)
            wob = (rng.uniform(-0.25, 0.25), rng.uniform(0.0, math.tau))
            u0 = rng.randrange(6) / 6.0
            m0 = rng.randrange(SLICES)
            phase = rng.random()
            base = len(out["pos"])
            for i in range(ROWS):
                f = i / (ROWS - 1.0)
                t = t0 + (t1 - t0) * f ** 0.92
                c, tan, back = g.frame(t)
                rx, rz = _lerp_keys(SECTION, t)
                a = phi + wob[0] * math.sin(f * 3.0 + wob[1]) * f * (0.4 if kind == "thatch" else 1.0)
                out_n = _norm(_add((math.sin(a) * rz, 0.0, 0.0), _mul(back, math.cos(a) * rx)))      # the section's own normal there
                side = _norm(_cross(tan, out_n))
                hw = half * (0.7 + 0.3 * _smooth(0.0, 0.25, f)) * (1.0 - 0.25 * f * f)
                lie = 1.0 - (1.0 - 1.0 / 1.07) * _smooth(0.5, 1.0, f) if kind == "thatch" else 1.0      # the thatch's ends lie down on the skin
                for col in range(3):
                    ex = rx * at[col] * full * lie + (up * _smooth(0.02, -0.06, t) if not fin else 0.0)
                    ez = rz * at[col] * full * lie + (up * _smooth(0.02, -0.06, t) if not fin else 0.0)
                    p = _add(c, _add((math.sin(a) * ex, 0.0, 0.0), _mul(back, math.cos(a) * ez)))
                    if fin:
                        p = _add(p, _mul(side, 0.004 * full if col == 1 else 0.0))
                    else:
                        p = _add(p, _add(_mul(side, hw * (col - 1.0)), _mul(out_n, 0.2 * hw * (1.0 if col == 1 else 0.0))))
                    lean = _norm(_sub(p, c))                                     # out from the tail's axis
                    # (and a little toward the back of the tail, away from the horse: its sides do not stand square to a light
                    # ahead of it, the rider's lantern, which shone through the horse onto them: gold threads down both edges)
                    nr = _norm(_add(_add(_mul(lean, 0.6), _mul(out_n, 0.2)), _mul(back, 0.35)))
                    face = side                                                 # (TANGENT: across a stave; a fin's own face)
                    tg = _norm(_sub(face, _mul(nr, nr[0] * face[0] + nr[1] * face[1] + nr[2] * face[2])))
                    out["pos"].append(p)
                    out["nrm"].append(nr)
                    out["tan"].append(tg + (1.0,))
                    # (well inside the strip: its neighbours in the atlas, the tack's gold, bled into the cards' edges)
                    out["uv"].append((ATLAS_HAIR + (1.0 - ATLAS_HAIR) * (0.2 + 0.7 * (u0 + col / 12.0)), 0.01 + 0.98 * f))
                    out["uv2"].append(((m0 + 0.04 + 0.92 * col * 0.5) / SLICES, f))
                    # (deep in the tail, at the root, and on the side that hangs against the horse: little light gets there)
                    shut = (0.5 + 0.5 * min(at[col], 1.0) * (0.6 + 0.4 * _smooth(0.0, 0.3, f))) * (1.0 - 0.55 * _smooth(1.4, 2.7, away))
                    out["col"].append((shut, f, phase, 0.0 if fin else 1.0))
                    # what lies on the dock is the dock's (the body's: it does not lift with the tail), easing over the dock's
                    # last third into the tail's bones; the hair that hangs below it is the bones' alone
                    hold = 1.0 - _smooth(0.4 * g.knots[1], 1.5 * g.knots[1], t) if t0 < 0.0 else 0.0
                    w = sorted([(skin_index["hips"], hold)] + [(j, x * (1.0 - hold)) for j, x in g.weights(t, skin_index)], key=lambda q: -q[1])[:4]
                    sm = sum(x for _, x in w)
                    out["jnt"].append(tuple(j if x > 0.0 else 0 for j, x in w))
                    out["wgt"].append(tuple(x / sm for _, x in w))
            for i in range(ROWS - 1):
                for col in range(2):
                    a0 = base + i * 3 + col
                    b0 = a0 + 3
                    out["idx"] += [a0, a0 + 1, b0, a0 + 1, b0 + 1, b0]          # (a stave's front faces out of the tail)
    return out


def _acc(j, blob, values, comp, typ, fmt, target, minmax=False):
    """Append `values` (flat) as an accessor; -> its index."""
    blob.extend(b"\0" * ((4 - len(blob) % 4) % 4))
    raw = struct.pack("<%d%s" % (len(values), fmt), *values)
    j["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(raw), "target": target})
    blob.extend(raw)
    n = G.NCOMP[typ]
    a = {"bufferView": len(j["bufferViews"]) - 1, "componentType": comp, "count": len(values) // n, "type": typ}
    if minmax:
        a["min"] = [min(values[k::n]) for k in range(n)]
        a["max"] = [max(values[k::n]) for k in range(n)]
    j["accessors"].append(a)
    return len(j["accessors"]) - 1


def splice(path, breed):
    """Take the old ribbons out of `path`'s horse and put the cards in as the mesh "horse_tail"; -> a line of what was done."""
    vol, seed = BREEDS[breed]
    with open(path, "rb") as f:
        j, binb = G.parse(f.read())
    blob = bytearray(binb)
    skin = j["skins"][0]
    names = [j["nodes"][q]["name"] for q in skin["joints"]]
    skin_index = {nm: i for i, nm in enumerate(names)}
    world = G.world_matrices(j)
    joints = [(world[skin["joints"][skin_index[b]]][12], world[skin["joints"][skin_index[b]]][13], world[skin["joints"][skin_index[b]]][14]) for b in TAIL_BONES]
    body_node = next(i for i, nd in enumerate(j["nodes"]) if nd.get("name") == "horse" and "mesh" in nd)
    prim = j["meshes"][j["nodes"][body_node]["mesh"]]["primitives"][0]
    at = prim["attributes"]
    pos = G.acc_values(j, binb, at["POSITION"])
    jo = G.acc_values(j, binb, at["JOINTS_0"])
    we = G.acc_values(j, binb, at["WEIGHTS_0"])
    idx = G.acc_values(j, binb, prim["indices"])
    tail_j = set(skin_index[b] for b in TAIL_BONES)
    nv = len(pos) // 3
    old = [sum(we[v * 4 + k] for k in range(4) if jo[v * 4 + k] in tail_j) > 0.5 for v in range(nv)]
    cut = 0
    if any(old):
        # the body without its ribbons: every attribute rewritten without their vertices
        remap = {}
        for v in range(nv):
            if not old[v]:
                remap[v] = len(remap)
        tris = [idx[t:t + 3] for t in range(0, len(idx), 3)]
        keep = [t for t in tris if not any(old[v] for v in t)]
        cut = len(tris) - len(keep)
        for name, typ in (("POSITION", "VEC3"), ("NORMAL", "VEC3"), ("TEXCOORD_0", "VEC2"), ("JOINTS_0", "VEC4"), ("WEIGHTS_0", "VEC4")):
            a = j["accessors"][at[name]]
            n = G.NCOMP[typ]
            vals = G.acc_values(j, binb, at[name])
            vals = [vals[v * n + k] for v in range(nv) if not old[v] for k in range(n)]
            at[name] = _acc(j, blob, vals, a["componentType"], typ, G.FMT[a["componentType"]], 34962, name == "POSITION")
        flat = [remap[v] for t in keep for v in t]
        big = len(remap) > 65535
        prim["indices"] = _acc(j, blob, flat, 5125 if big else 5123, "SCALAR", "I" if big else "H", 34963)
    size = joints[0][1] / 1.44                    # (a palfrey's tail0 stands 1.44 m up)
    c = cards(joints, size, vol, seed, skin_index)
    flat = lambda rows: [x for r in rows for x in r]  # noqa: E731
    mesh = {"name": "horse_tail", "primitives": [{"attributes": {
        "POSITION": _acc(j, blob, flat(c["pos"]), 5126, "VEC3", "f", 34962, True),
        "NORMAL": _acc(j, blob, flat(c["nrm"]), 5126, "VEC3", "f", 34962),
        "TANGENT": _acc(j, blob, flat(c["tan"]), 5126, "VEC4", "f", 34962),
        "TEXCOORD_0": _acc(j, blob, flat(c["uv"]), 5126, "VEC2", "f", 34962),
        "TEXCOORD_1": _acc(j, blob, flat(c["uv2"]), 5126, "VEC2", "f", 34962),
        "COLOR_0": _acc(j, blob, flat(c["col"]), 5126, "VEC4", "f", 34962),
        "JOINTS_0": _acc(j, blob, flat(c["jnt"]), 5121, "VEC4", "B", 34962),
        "WEIGHTS_0": _acc(j, blob, flat(c["wgt"]), 5126, "VEC4", "f", 34962),
    }, "indices": _acc(j, blob, c["idx"], 5123, "SCALAR", "H", 34963)}]}
    node = next((i for i, nd in enumerate(j["nodes"]) if nd.get("name") == "horse_tail"), -1)
    if node >= 0:
        j["meshes"][j["nodes"][node]["mesh"]] = mesh
    else:
        j["meshes"].append(mesh)
        j["nodes"].append({"mesh": len(j["meshes"]) - 1, "name": "horse_tail", "skin": j["nodes"][body_node]["skin"]})
        parent = next(nd for nd in j["nodes"] if body_node in nd.get("children", []))
        parent["children"].append(len(j["nodes"]) - 1)
    G.write_safe(path, G.repack(j, bytes(blob)))
    return "TAIL %s: %d old ribbon triangles out, %d cards in (%d triangles, %d vertices), tail %.2f m long" % (
        breed, cut, len(c["pos"]) // (3 * ROWS), len(c["idx"]) // 3, len(c["pos"]), Guide(joints, size).length)


def mask(path, size=1024, seed=11):
    """The strands' mask, SLICES card strips side by side: alpha = hair (solid at the root, locks and fine hairs that taper
    and end at their own lengths; ragged toward the strip's sides), r = each lock's own shade, g = how near a lock's middle,
    b = the lock's roundness across the strip (a tangent-space normal's x: each lock a little cylinder, 128 flat). Where
    locks lie over one another their shade and roundness are mixed by how much of each is there: no seam between them."""
    from array import array
    rng = random.Random(seed)
    w = size // SLICES
    n = size * size
    alpha = array('f', bytes(4 * n))
    wsum = array('f', bytes(4 * n))                       # the weights the three below are mixed by
    shade = array('f', bytes(4 * n))
    core = array('f', bytes(4 * n))
    lean = array('f', bytes(4 * n))
    for s in range(SLICES):
        x_lo = s * w
        locks = []
        for k in range(11):                                  # the locks: 5-10 mm of hair each
            x0 = w * (0.5 + 0.4 * (rng.random() + rng.random() - 1.0))
            locks.append((x0, rng.uniform(4.5, 8.5), rng.choice((1.0, 1.0, 1.0, 0.93, 0.86, 0.76, 0.64)) - rng.uniform(0.0, 0.04), rng.uniform(0.45, 1.0), 1.0))
        for k in range(16):                                  # fine hairs between and beyond them
            x0 = w * (0.5 + 0.46 * (rng.random() + rng.random() - 1.0))
            locks.append((x0, rng.uniform(1.4, 2.4), rng.uniform(0.5, 1.0), rng.uniform(0.6, 1.0), 0.85))
        for x0, sig, end, tone, top in locks:
            a1, f1, p1 = rng.uniform(1.0, 4.0), rng.uniform(0.6, 1.8), rng.uniform(0.0, math.tau)
            a2, f2, p2 = rng.uniform(0.3, 1.2), rng.uniform(3.0, 7.0), rng.uniform(0.0, math.tau)
            fan = (x0 - w * 0.5) * rng.uniform(0.0, 0.25)
            for row in range(size):
                v = row / (size - 1.0)
                if v > end:
                    break
                thin = 1.0 - 0.6 * _smooth(end - 0.35, end, v)           # a lock thins to its point
                sg = sig * thin
                amp = top * (1.0 - _smooth(end - 0.05, end, v))
                x = x0 + a1 * math.sin(math.tau * f1 * v + p1) * v + a2 * math.sin(math.tau * f2 * v + p2) * v + fan * v
                r = int(sg * 2.6) + 1
                for px in range(int(x) - r, int(x) + r + 1):
                    if px < 1 or px >= w - 1:
                        continue
                    d = (px + 0.5 - x) / sg
                    a = amp * math.exp(-0.5 * d * d)
                    q = row * size + x_lo + px
                    if a > alpha[q]:
                        alpha[q] = a
                    wt = a * a
                    wsum[q] += wt
                    shade[q] += wt * tone
                    core[q] += wt * max(0.0, 1.0 - abs(d) * 0.5)
                    lean[q] += wt * max(-1.0, min(1.0, d / 2.0))
        for row in range(int(size * 0.34)):                  # the root: one body of hair, opening into the locks
            v = row / (size - 1.0)
            body = 1.0 - _smooth(0.06, 0.33, v)
            for px in range(1, w - 1):
                edge = _smooth(0.0, 9.0 + 14.0 * v * 3.0, px) * _smooth(0.0, 9.0 + 14.0 * v * 3.0, w - 1 - px)
                q = row * size + x_lo + px
                a = body * edge
                if a > alpha[q]:
                    alpha[q] = a
                wsum[q] += 0.15 * a                           # (the locks under it keep their own shade and roundness)
                shade[q] += 0.15 * a * 0.72
                core[q] += 0.15 * a * 0.6
    # a card that starts in the open (under the dock, inside the tail) starts as hair does, strand by strand, not as a cut edge
    ragged = [0.012 + 0.03 * (0.5 + 0.5 * math.sin(x * 0.61 + 1.3 * math.sin(x * 0.173))) for x in range(size)]
    raw = bytearray()
    for row in range(size):
        raw.append(0)
        v = row / (size - 1.0)
        for x in range(size):
            q = row * size + x
            ws = wsum[q]
            if v < 0.06:
                alpha[q] *= _smooth(ragged[x] * 0.3, ragged[x], v)
            if ws > 1e-6:
                raw += bytes((int(255.0 * shade[q] / ws), int(255.0 * min(1.0, core[q] / ws)), int(128.0 + 90.0 * lean[q] / ws), int(255.0 * min(1.0, alpha[q]))))
            else:
                raw += b"\xb0\x80\x80\x00"

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)
    return "TAIL mask %s (%d x %d, %d strips)" % (path, size, size, SLICES)


if __name__ == "__main__":
    args = sys.argv[1:]
    which = [args[i + 1] for i, a in enumerate(args) if a == "--breed"] or list(BREEDS)
    if "--no-tex" not in args:
        print(mask(os.path.join(ROOT, "art", "textures", "horse_tail_strands.png")))
    for b in which:
        print(splice(os.path.join(ROOT, "art", "models", "horse_%s.glb" % b), b))
