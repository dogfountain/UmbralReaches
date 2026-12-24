"""The walker's ways through a hero landmark's rock, opened in the exported GLB itself (landmark_falling_mountain.py and
landmark_moonbridge.py call it last; `-- --ways` runs it alone on the shipped file, with no bake).

The rock is remeshed, roughened and reduced after its passages are cut, so it swells back over the treads and closes what is
narrow. Here, on the finished triangles, exactly:
  carve(lane)   the drawn rock over a flight sinks under its treads, with a clean wall either side; the colliding rock there goes
  cut(box)      all rock inside a box goes (a doorway through a closed wall)
  line(box)     the walls and the ceiling of a cut passage, in the masonry's stone, drawn and solid
Everything is in the game's frame (the GLB's own). Plain numpy: no bpy."""
import json
import math
import struct

import numpy as np

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        self.path = path
        b = open(path, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        self.j = json.loads(b[20:20 + n])
        self.bin = b[28 + n:]
        self.acc = [self._read(i) for i in range(len(self.j["accessors"]))]

    def _read(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        dt, c = np.dtype(CT[a["componentType"]]), NC[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        st = v.get("byteStride", 0) or dt.itemsize * c
        if st == dt.itemsize * c:
            return np.frombuffer(self.bin, dt, a["count"] * c, o).reshape(-1, c).copy()
        return np.stack([np.frombuffer(self.bin, dt, c, o + k * st) for k in range(a["count"])])

    def mesh(self, part):
        """The first primitive of the node whose name holds `part`."""
        for n in self.j["nodes"]:
            if part in n.get("name", "") and "mesh" in n:
                assert not any(k in n for k in ("matrix", "translation", "rotation", "scale")), n["name"]
                return Mesh(self, self.j["meshes"][n["mesh"]]["primitives"][0])
        raise KeyError(part)

    def save(self):
        out, views = bytearray(), []

        def put(raw, target=None):
            while len(out) % 4:
                out.append(0)
            views.append({"buffer": 0, "byteOffset": len(out), "byteLength": len(raw), **({"target": target} if target else {})})
            out.extend(raw)
            return len(views) - 1

        old = self.j["bufferViews"]
        for im in self.j.get("images", []):
            if "bufferView" in im:
                v = old[im["bufferView"]]
                im["bufferView"] = put(self.bin[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]])
        for a, d in zip(self.j["accessors"], self.acc):
            t = old[a["bufferView"]].get("target")
            a["bufferView"] = put(d.tobytes(), t)
            a.pop("byteOffset", None)
            a["count"] = len(d)
            if "min" in a:
                a["min"], a["max"] = [float(x) for x in d.min(0)], [float(x) for x in d.max(0)]
        while len(out) % 4:
            out.append(0)
        self.j["bufferViews"] = views
        self.j["buffers"] = [{"byteLength": len(out)}]
        js = json.dumps(self.j, separators=(",", ":")).encode()
        js += b" " * (-len(js) % 4)
        with open(self.path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(out)) + struct.pack("<I4s", len(js), b"JSON") + js
                    + struct.pack("<I4s", len(out), b"BIN\0") + out)


class Mesh:
    """One primitive as rows of numbers (position first), and its triangles."""

    def __init__(self, g, prim):
        self.g, self.prim = g, prim
        self.keys = ["POSITION"] + [k for k in prim["attributes"] if k != "POSITION"]
        self.w = [NC[g.j["accessors"][prim["attributes"][k]]["type"]] for k in self.keys]
        self.v = np.concatenate([g.acc[prim["attributes"][k]].astype(np.float64) for k in self.keys], 1)
        self.t = g.acc[prim["indices"]].reshape(-1, 3).astype(np.int64)
        self.new, self.nt = [], []

    def at(self, key):
        if key not in self.keys:
            return None
        i = self.keys.index(key)
        return slice(sum(self.w[:i]), sum(self.w[:i + 1]))

    def poly(self, rows, normal=None):
        """A convex polygon of rows; `normal` sets which way it faces and its shading."""
        rows = np.asarray(rows)
        if len(rows) < 3:
            return
        if normal is not None:
            nn = np.cross(rows[1, :3] - rows[0, :3], rows[2, :3] - rows[0, :3])
            if nn @ np.asarray(normal) < 0:
                rows = rows[::-1]
            if "NORMAL" in self.keys:
                rows = rows.copy()
                rows[:, self.at("NORMAL")] = normal
        k = len(self.v) + sum(len(r) for r in self.new)
        self.new.append(rows)
        self.nt += [(k, k + i, k + i + 1) for i in range(1, len(rows) - 1)]

    def split(self, frame, lo, hi, inside):
        """Every triangle that meets the box lo..hi of `frame` (rows -> box coordinates) is cut along its faces: what lies outside
        stays, what lies inside goes to `inside(rows)`."""
        q = frame(self.v[:, :3])
        tq = q[self.t]
        hit = ~((tq.max(1) <= lo + 1e-6) | (tq.min(1) >= hi - 1e-6)).any(1)
        for tri in self.t[hit]:
            p = self.v[tri]
            for ax in range(3):
                for sg, lim in ((1.0, lo[ax]), (-1.0, hi[ax])):
                    if len(p) < 3:
                        break
                    d = sg * (frame(p[:, :3])[:, ax] - lim)
                    if (d >= -1e-7).all():
                        continue
                    keep, out = [], []
                    for i in range(len(p)):
                        a, b, da, db = p[i], p[(i + 1) % len(p)], d[i], d[(i + 1) % len(p)]
                        (keep if da >= 0 else out).append(a)
                        if da * db < 0:
                            m = a + (b - a) * (da / (da - db))
                            keep.append(m)
                            out.append(m)
                        elif da == 0 and db < 0:
                            out.append(a)
                        elif db == 0 and da < 0:
                            out.append(b)
                    self.poly(out)
                    p = np.array(keep)
            if len(p) >= 3:
                inside(p)
        self.t = self.t[~hit]
        self.flush()

    def flush(self):
        if self.new:
            self.v = np.concatenate([self.v] + self.new)
            self.t = np.concatenate([self.t, np.array(self.nt, dtype=np.int64)])
            self.new, self.nt = [], []

    def done(self):
        self.flush()
        used, inv = np.unique(self.t, return_inverse=True)
        v = self.v[used]
        c = 0
        for k, w in zip(self.keys, self.w):
            i = self.prim["attributes"][k]
            dt = self.g.acc[i].dtype
            d = v[:, c:c + w]
            self.g.acc[i] = (np.round(d) if dt != np.float32 else d).astype(dt)
            c += w
        i = self.prim["indices"]
        big = len(used) > 65535
        self.g.j["accessors"][i]["componentType"] = 5125 if big else 5123
        self.g.acc[i] = inv.reshape(-1, 1).astype(np.uint32 if big else np.uint16)


def lane_frame(a, b, y0, y1, lift):
    """(along, over the treads' line, to the right) of a flight from a to b (xz), y0 to y1."""
    d = np.array([b[0] - a[0], b[1] - a[1]], dtype=np.float64)
    ln = float(np.hypot(*d))
    u = d / ln

    def f(p):
        x, z = p[:, 0] - a[0], p[:, 2] - a[1]
        s = x * u[0] + z * u[1]
        return np.stack([s, p[:, 1] - (y0 + lift + (y1 - y0) * np.clip(s / ln, 0.0, 1.0)), z * u[0] - x * u[1]], 1)
    return f, ln, u


def carve(m, frame, lo, hi, u, sink=None):
    """The rock over a lane: with `sink` (drawn) it goes down to that far over the treads' line and walls close its sides; without, it goes."""
    lo, hi = np.asarray(lo, dtype=np.float64), np.asarray(hi, dtype=np.float64)
    right = np.array([-u[1], 0.0, u[0]])
    ahead = np.array([u[0], 0.0, u[1]])

    def inside(p):
        if sink is None:
            return
        q = frame(p[:, :3])
        low = p.copy()
        low[:, 1] -= q[:, 1] - sink
        m.poly(low, (0.0, 1.0, 0.0))
        for i in range(len(p)):
            k = (i + 1) % len(p)
            for ax, lim, n in ((2, lo[2], right), (2, hi[2], -right), (0, lo[0], ahead), (0, hi[0], -ahead)):
                if abs(q[i, ax] - lim) < 1e-5 and abs(q[k, ax] - lim) < 1e-5 and max(q[i, 1], q[k, 1]) > sink + 0.02:
                    m.poly([p[i], p[k], low[k], low[i]], n)
    m.split(frame, lo, hi, inside)


def cut(m, lo, hi):
    m.split(lambda p: p, np.asarray(lo, dtype=np.float64), np.asarray(hi, dtype=np.float64), lambda p: None)


def quad(m, pts, n, tile=2.0):
    """A flat piece facing n in the masonry's own dress: its commonest row, a planar UV, the block tone it has."""
    row = np.median(m.v[:: max(1, len(m.v) // 4000)], 0)
    rows = np.repeat(row[None], len(pts), 0)
    pts = np.asarray(pts, dtype=np.float64)
    rows[:, :3] = pts
    uv = m.at("TEXCOORD_0")
    if uv:
        ax = int(np.argmax(np.abs(n)))
        rows[:, uv] = pts[:, [i for i in range(3) if i != ax]] / tile
    m.poly(rows, n)


def box(m, lo, hi):
    """A block: its five faces over the ground."""
    (x0, y0, z0), (x1, y1, z1) = lo, hi
    quad(m, [(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], (0, 1, 0))
    for x, s in ((x0, -1), (x1, 1)):
        quad(m, [(x, y0, z0), (x, y0, z1), (x, y1, z1), (x, y1, z0)], (s, 0, 0))
    for z, s in ((z0, -1), (z1, 1)):
        quad(m, [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)], (0, 0, s))


def falling_mountain(path, flights, slot, half_w, inn, cave, slot_x, stones):
    g = Glb(path)
    rock, solid, hewn = g.mesh("Cliff__rock"), g.mesh("Cliff-colonly"), g.mesh("FallingMountain__hewn")
    walk = g.mesh("falling_mountain-colonly")
    for (a, b, y0, y1), n in [(f, 19) for f in flights] + [(slot, 15)]:
        frame, ln, u = lane_frame(a, b, y0, y1, (y1 - y0) / n * 0.5)
        # a tread reaches `inn` metres into the rock behind it (away from +z, the open side): that much stays
        lo, hi = -half_w, half_w
        if n == 19:
            lo, hi = (-half_w + inn, half_w) if u[0] > 0 else (-half_w, half_w - inn)
        carve(rock, frame, (-0.2, -0.12, lo), (ln + 0.2, 2.1, hi), u, -0.12)
        carve(solid, frame, (-0.4, -0.5, lo - 0.1), (ln + 0.4, 2.1, hi + 0.1), u)
    # the passage from the slot's head to the cave: the turn at the head, then a narrower way in (the cave's back wall stands at z -31.5)
    y, top = cave[1], cave[1] + 3.0
    x0, xs, xm, x1 = slot_x - 0.9, slot_x + 0.9, cave[0] - 1.0, cave[0] + 0.7
    z0, zm, z1, zs = -32.6, -31.15, -30.0, -29.1
    for m in (rock, solid):
        cut(m, (x0, y - 0.05, z0), (xm, top, z1))
        cut(m, (xm - 0.01, y - 0.05, zm), (x1, top, z1))
        cut(m, (x0, y - 0.05, z1 - 0.01), (xs, top, zs))
    lo = y - 1.2
    for m in (hewn, solid):
        for (xa, xb, za, zb) in ((x0, xm, z0, z1), (xm, x1, zm, z1), (x0, xs, z1, zs)):
            quad(m, [(xa, top, za), (xb, top, za), (xb, top, zb), (xa, top, zb)], (0, -1, 0))
            quad(m, [(xa, lo, za), (xb, lo, za), (xb, lo, zb), (xa, lo, zb)], (0, 1, 0))          # (under the flags: no sky between them)
        for (xa, xb, z, n) in ((x0, xm, z0, 1), (xm, x1, zm, 1), (xs, x1, z1, -1)):
            quad(m, [(xa, lo, z), (xb, lo, z), (xb, top, z), (xa, top, z)], (0, 0, n))
        for (x, za, zb, n) in ((x0, z0, zs, 1), (xs, z1, zs, -1), (xm, z0, zm, -1)):
            quad(m, [(x, lo, za), (x, lo, zb), (x, top, zb), (x, top, za)], (n, 0, 0))
    for lo, hi in stones:                       # the way on from the dry bank
        box(hewn, lo, hi)
        box(walk, lo, hi)
    for m in (rock, solid, hewn, walk):
        m.done()
    g.save()


def moonbridge(path, top_x, landing, lane_z):
    """The top landing's slab stops where the last flight arrives (it ran on over the flight's last steps, a wall of 0.75 m)."""
    g = Glb(path)
    m = g.mesh("moonbridge-colonly")
    x0, z0, x1, z1, y = landing
    # only the slab's own faces: the flight's ramp runs through the same room
    lo, hi = np.array((x0, y - 0.4, z0)) - 0.02, np.array((x1, y, z1)) + 0.02
    slab = ((m.v[:, :3] > lo) & (m.v[:, :3] < hi)).all(1)[m.t].all(1)
    rest, m.t = m.t[~slab], m.t[slab]
    cut(m, (x0 - 0.1, y - 0.45, z0 - 0.1), (top_x, y + 0.05, lane_z))
    m.t = np.concatenate([rest, m.t])
    m.done()
    g.save()
