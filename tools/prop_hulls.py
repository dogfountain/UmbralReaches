#!/usr/bin/env python3
"""Writes core/world/realm/prop_hulls.gd: the outline (a convex hull of at most ~32 points) of every prop model that has no collision
of its own and whose plain box or drum would stop you well off what is drawn (a grave mound, a cairn, a plough, a scarecrow).
prop_solids.gd gives those the hull; the rest keep their box. Run it after a prop is added or remodelled:
    python3 tools/prop_hulls.py            (needs numpy and scipy)
"""
import glob, json, os, re, struct
import numpy as np
from scipy.spatial import ConvexHull

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORSE = 0.8        # the hull holds less than this share of the box it replaces
MIN_H, MAX_W, PULL = 0.35, 4.5, 0.88      # as prop_solids.gd
DIRS = 40


def positions(path):
    """The vertices of the `<part>__<set>` meshes (what SiteProps.parts draws), or None when the file has its own -colonly node."""
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j, body = json.loads(b[20:20 + n]), b[20 + n + 8:]
    if any("colonly" in k.get("name", "") for k in j.get("nodes", [])):
        return None
    out = []
    for k in j.get("nodes", []):
        if "mesh" not in k or "__" not in k.get("name", ""):
            continue
        for p in j["meshes"][k["mesh"]]["primitives"]:
            a = j["accessors"][p["attributes"]["POSITION"]]
            if a["componentType"] != 5126:
                return None
            v = j["bufferViews"][a["bufferView"]]
            at, step = v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", 12)
            raw = np.frombuffer(body, np.uint8, count=step * (a["count"] - 1) + 12, offset=at)
            idx = np.arange(a["count"])[:, None] * step + np.arange(12)
            out.append(raw[idx].copy().view(np.float32).reshape(-1, 3))
    return np.concatenate(out) if out else None


def main():
    solids = open(os.path.join(ROOT, "core/world/realm/prop_solids.gd")).read()
    soft = set(re.findall(r'"([a-z0-9_]+)"', solids[solids.index("SOFT_PROPS"):solids.index("static var _shapes")]))
    i = np.arange(DIRS) + 0.5                       # evenly spread ways to look for the farthest point
    up, turn = 1 - 2 * i / DIRS, np.pi * (1 + 5 ** 0.5) * i
    ways = np.stack([np.sqrt(1 - up ** 2) * np.cos(turn), up, np.sqrt(1 - up ** 2) * np.sin(turn)], 1)
    ways = np.concatenate([ways, np.eye(3), -np.eye(3)])
    rows = []
    for path in sorted(glob.glob(os.path.join(ROOT, "art/models/props/*.glb"))):
        name = os.path.basename(path)[:-4]
        v = None if name in soft else positions(path)
        if v is None:
            continue
        size = v.max(0) - v.min(0)
        wide = max(size[0], size[2])
        if size[1] < MIN_H or wide > MAX_W:
            continue
        drum = min(size[0], size[2]) > wide * 0.82
        box = np.pi * (wide * 0.5 * PULL) ** 2 * size[1] if drum else size.prod() * PULL ** 2
        if ConvexHull(v).volume > box * WORSE:
            continue
        pts = np.unique(np.round(v[np.argmax(v @ ways.T, axis=0)], 3), axis=0)
        rows.append('\t"%s": [%s],' % (name, ", ".join("%g, %g, %g" % tuple(p) for p in pts)))
    with open(os.path.join(ROOT, "core/world/realm/prop_hulls.gd"), "w") as f:
        f.write("extends RefCounted\n"
            "## Written by tools/prop_hulls.py: the outlines of the props whose box would stop you well off what is drawn (prop_solids.gd).\n"
            "## name -> x, y, z of each corner, in the model's own frame. Load by path (no class_name).\n\nconst HULLS := {\n" + "\n".join(rows) + "\n}\n")
    print(len(rows), "outlines")


if __name__ == "__main__":
    main()
