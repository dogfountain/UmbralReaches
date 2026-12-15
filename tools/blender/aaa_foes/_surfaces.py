"""Real surfaces under the foes' paint (14 Dec): each worn or carried piece gets a photographed CC0 material's relief, grain and
sheen laid into its own pictures (art/blender/cc0/<set>: Poly Haven and ambientCG, assets/provenance.csv). The kind's colours
stay its own: only the material's light and dark (as a ratio about its mean), its normal, its roughness and its occlusion go in,
projected from three sides by the texel's place on the body at rest, so a weave or a grain is one size over every piece and
never stretched by a UV island. Called by aaa_foe.build after the kind's gear(), on every object it exports. Not a kind."""
import os
import sys

import bpy
import numpy as np

B = sys.modules["__main__"]          # aaa_foe.py runs as the script: its posmap, LUM, image
CC0 = os.path.join(B.F.ROOT, "art", "blender", "cc0")

# set: (metres a tile, albedo, normal, roughness, occlusion strength; grain: the picture's v runs up the piece)
SETS = {
    "hessian": (0.4, 0.8, 1.6, 0.3, 0.8, False),
    "wool": (0.35, 0.45, 1.0, 0.2, 0.5, False),
    "leather": (0.35, 0.75, 1.5, 0.5, 0.6, False),
    "ivory": (0.3, 0.85, 1.5, 0.4, 0.7, False),
    "iron": (0.5, 0.5, 1.3, 0.5, 0.5, False),
    "rust": (0.4, 0.7, 1.4, 0.35, 0.7, False),
    "mail": (0.14, 0.9, 2.2, 0.3, 1.0, False),
    "wood": (0.6, 0.8, 1.5, 0.4, 0.7, True),
}
# piece: set (the same name in every kind: a hood is wool wherever it is worn)
PIECES = {
    "G_Hood": "wool", "G_Robe": "wool", "G_Trews": "wool", "G_Breeches": "wool",
    "G_Mantle": "hessian", "G_Pall": "hessian", "G_Shroud": "hessian", "G_Kilt": "hessian", "G_Loin": "hessian",
    "G_Rag": "hessian", "G_Wraps": "hessian",
    "G_Apron": "leather", "G_Strap": "leather", "G_Straps": "leather", "G_Harness": "leather", "G_Belt": "leather",
    "G_Bracer": "leather", "G_Bib": "leather", "G_Guards": "leather", "G_Quiver": "leather", "G_Pauldron": "leather",
    "G_Sinew": "leather",
    "G_Mail": "mail",
    "G_Plate": "iron", "G_Helm": "iron", "G_Gauntlet": "iron", "G_Ladle": "iron", "G_Cage": "iron", "G_Bells": "iron",
    "Bell": "iron", "G_Cradle": "rust",
    "G_Ribs": "ivory", "G_Skull": "ivory", "G_Crest": "ivory", "G_Plates": "ivory", "G_Rib": "ivory", "G_Quills": "ivory",
    "G_Teeth": "ivory", "G_Claws": "ivory", "G_Charms": "ivory",
    "G_Staff": "wood", "G_Cudgel": "wood", "Kin_shield_hand_l": "wood",   # (not the Husk's spade: its riveted iron blade smeared as wood)
}
KINDS = {                            # kind: {piece: set or None}, where a kind's piece is not what the name says
    "husk": {"G_Strap": None},       # (its bands are laid with leather along their own length: _robed.band_paint)
}
_loaded = {}


def _pixels(path):
    img = bpy.data.images.load(path)
    img.colorspace_settings.name = "Non-Color"
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    bpy.data.images.remove(img)
    return a.reshape(h, w, 4)


def _set(name):
    """A set's pictures: the colour's light as a ratio about its mean, the normal's tilt (x, y), roughness about its mean,
    occlusion as a ratio about its mean."""
    if name not in _loaded:
        d = os.path.join(CC0, name)
        lum = _pixels(os.path.join(d, "color.jpg"))[..., :3] @ B.LUM
        tilt = _pixels(os.path.join(d, "normal.jpg"))[..., :2] * 2.0 - 1.0
        rough = _pixels(os.path.join(d, "rough.jpg"))[..., 0]
        ao = _pixels(os.path.join(d, "ao.jpg"))[..., 0]
        t = np.dstack([lum / max(float(lum.mean()), 1e-3), tilt, rough - float(rough.mean()), ao / max(float(ao.mean()), 1e-3)])
        mips = [t]
        while min(mips[-1].shape[:2]) > 4:                   # (each level half the last: a texel that spans many of the set's own
            m = mips[-1]                               # samples reads the level that holds it, not a sparkle of single ones)
            m = m[:m.shape[0] // 2 * 2, :m.shape[1] // 2 * 2]
            mips.append(0.25 * (m[0::2, 0::2] + m[1::2, 0::2] + m[0::2, 1::2] + m[1::2, 1::2]))
        _loaded[name] = mips
    return _loaded[name]


def _sample(t, u, v):
    """Bilinear, wrapped: t (h, w, c) at u, v (n) in tiles."""
    h, w = t.shape[:2]
    x, y = np.mod(u, 1.0) * w - 0.5, np.mod(v, 1.0) * h - 0.5
    x0, y0 = np.floor(x), np.floor(y)
    fx, fy = (x - x0)[:, None], (y - y0)[:, None]
    x0, y0 = x0.astype(int) % w, y0.astype(int) % h
    x1, y1 = (x0 + 1) % w, (y0 + 1) % h
    return (t[y0, x0] * (1 - fx) + t[y0, x1] * fx) * (1 - fy) + (t[y1, x0] * (1 - fx) + t[y1, x1] * fx) * fy


def _detail(name, p, n, foot):
    """The set at places p (n, 3) facing n (n, 3), seen from the three sides and blended by the facing; foot (n): metres a
    texel of the piece's picture spans there, which picks the level (a picture spread thin over a long robe read the weave
    as speckle and smeared streaks, 14 Dec)."""
    size, *_k, grain = SETS[name]
    mips = _set(name)
    lod = np.clip(np.log2(np.maximum(foot / size * mips[0].shape[0], 1e-6)) + 0.5, 0.0, len(mips) - 1.0)
    lo = np.floor(lod).astype(int)
    fr = (lod - lo)[:, None]
    out = np.zeros((len(p), mips[0].shape[2]), np.float32)
    for lv in np.unique(lo):
        k = lo == lv
        a = _sides(mips[lv], p[k], n[k], size, grain)
        b = _sides(mips[min(lv + 1, len(mips) - 1)], p[k], n[k], size, grain)
        out[k] = a * (1 - fr[k]) + b * fr[k]
    return out


def _sides(t, p, n, size, grain):
    w = np.abs(n) ** 4
    w /= np.maximum(w.sum(1, keepdims=True), 1e-6)
    q = p / size
    out = np.zeros((len(p), t.shape[2]), np.float32)
    # (a side's own offset: the three projections' features never line up where they blend)
    for ax, (a, b), off in ((0, (1, 2), 0.37), (1, (0, 2), 0.71), (2, (0, 1), 0.13)):
        u, v = q[:, a] + off, q[:, b]
        if grain and ax != 2:                          # (wood's grain runs along a picture's x: turned so it runs up a haft)
            u, v = q[:, b], q[:, a] + off
        out += _sample(t, u, v) * w[:, ax:ax + 1]
    return out


def _footprint(pos, hit):
    """Metres between a texel's place and its neighbours' (the larger way), where both lie on one island; elsewhere the
    piece's median."""
    f = np.zeros(hit.shape, np.float32)
    for ax in (0, 1):
        d = np.linalg.norm(np.roll(pos, -1, ax) - pos, axis=2)
        ok = hit & np.roll(hit, -1, ax) & (d < 0.05)
        f = np.maximum(f, np.where(ok, d, 0.0))
    med = float(np.median(f[f > 0])) if (f > 0).any() else 0.002
    return np.where(f > 0, f, med)


def _socket_image(nt, b, socket):
    """The picture node behind a Principled input (through a normal map or a colour split), or None."""
    if not b.inputs[socket].links:
        return None
    node = b.inputs[socket].links[0].from_node
    while node.type != "TEX_IMAGE":
        ins = [i for i in node.inputs if i.links]
        if not ins:
            return None
        node = ins[0].links[0].from_node
    return node


def _read(img, size):
    w, h = img.size
    a = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(a)
    a = a.reshape(h, w, 4)
    if (w, h) == (size, size):
        return a
    ys = ((np.arange(size) + 0.5) / size * h).astype(int)
    xs = ((np.arange(size) + 0.5) / size * w).astype(int)
    return a[ys][:, xs]


def apply(kind, objs, tmp):
    own = KINDS.get(kind, {})
    groups = {}                                        # material: [(object, set)] (carried gear shares one atlas)
    for o in objs:
        if o.type != "MESH" or not o.data.materials or o.data.materials[0] is None:
            continue
        name = o.name.split(".")[0]
        s = own.get(name, PIECES.get(name))
        if s:
            groups.setdefault(o.data.materials[0], []).append((o, s))
    for m, pieces in groups.items():
        nt = m.node_tree
        b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        na, nn, no = (_socket_image(nt, b, k) for k in ("Base Color", "Normal", "Roughness"))
        if na is None or na.image is None:
            continue
        size = na.image.size[0]
        alb = _read(na.image, size)
        nrm = _read(nn.image, size) if nn else np.dstack([np.full((size, size, 2), 0.5, np.float32), np.ones((size, size, 2), np.float32)])
        orm = _read(no.image, size) if no else np.dstack([np.ones((size, size), np.float32), np.full((size, size), 0.8, np.float32), np.zeros((size, size, 2), np.float32)])
        alb, nrm, orm = alb.copy(), nrm.copy(), orm.copy()
        done = np.zeros((size, size), bool)
        for o, s in pieces:
            pos, hit, fn = B.posmap(o, size, normals=True)
            hit &= ~done                               # (two pieces on one atlas: the first's texels are its own)
            done |= hit
            _size, ka, kn, kr, ko, _g = SETS[s]
            d = _detail(s, pos[hit], fn[hit], _footprint(pos, hit)[hit])
            alb[hit, :3] *= np.clip(1.0 + ka * (d[:, :1] - 1.0), 0.3, 1.8)
            t = nrm[hit, :2] * 2.0 - 1.0 + kn * d[:, 1:3]
            t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1.0)
            nrm[hit, :2] = t * 0.5 + 0.5
            nrm[hit, 2] = np.sqrt(np.clip(1.0 - (t ** 2).sum(1), 0.0, 1.0)) * 0.5 + 0.5
            orm[hit, 1] = np.clip(orm[hit, 1] + kr * d[:, 3], 0.05, 1.0)
            orm[hit, 0] = np.clip(orm[hit, 0] * (1.0 + ko * (d[:, 4] - 1.0)), 0.0, 1.0)
        base = m.name.split(".")[0]

        def swap(node, a, tag, data):                  # (under the old picture's name: the import writes its files by it; every
            old = node.image                           # node on the old picture: a carried atlas's occlusion has its own)
            name = old.name.split(".")[0] if old else base + "_" + tag
            if old:
                old.name = name + "_was"
            img = B.image(name, a, tmp, data)
            for n in nt.nodes:
                if n.type == "TEX_IMAGE" and n.image == old:
                    n.image = img
            return img
        swap(na, alb, "albedo", False)
        if nn:
            swap(nn, nrm, "normal", True)
        else:
            nm = nt.nodes.new("ShaderNodeNormalMap")
            t = nt.nodes.new("ShaderNodeTexImage")
            t.image = B.image(base + "_normal", nrm, tmp, True)
            nt.links.new(t.outputs["Color"], nm.inputs["Color"])
            nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
        if no:
            swap(no, orm, "orm", True)
        print("FOE surfaces %s: %s" % (base, ", ".join("%s %s" % (o.name, s) for o, s in pieces)))
