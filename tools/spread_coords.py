#!/usr/bin/env python3
"""Spread authored WORLD coordinates 1.5x about the spawn (docs/world_aaa/basis.md, Luke 24 Nov).

    tools/spread_coords.py FILE --lines A-B[,C-D...] [--kinds v2,v3,rect,num_x,num_z,off] [--dry]

Rewrites, on the given lines only, each literal:
    Vector2(x, z)          -> Vector2(sp(x), sp(z))
    Vector3(x, y, z)       -> Vector3(sp(x), y, sp(z))          (y, a height, is kept)
    Rect2(x, z, w, h)      -> Rect2(sp(x), sp(z), w*1.5, h*1.5)
    off  (an OFFSET literal, e.g. Endgame.O): Vector2/Vector3 x and z times 1.5, no pivot
sp(v) = PIVOT + (v - PIVOT) * 1.5 with PIVOT = (0, 33) (the spawn brazier). A point inside a LAND FRAME (Hearthward, the Well,
the siege lines, the quarry, the henge, the Anchorhold, the Spire, the Ossuary: FRAMES below = RealmLayout._frames) moves rigidly
with its place instead (a rect whose middle is in one keeps its size); --no-frames spreads everything plainly. Only literals whose components are plain
numbers are touched. Decide per line what is a world anchor (spread it) and what is a local offset inside a place (leave it):
this tool does the arithmetic, never the judgement. Prints every change; --dry changes nothing.
"""
import re
import sys

S = 1.5
PX, PZ = 0.0, 33.0
NUM = r"(-?\d+(?:\.\d+)?)"
V2 = re.compile(r"Vector2\(\s*" + NUM + r"\s*,\s*" + NUM + r"\s*\)")
V3 = re.compile(r"Vector3\(\s*" + NUM + r"\s*,\s*" + NUM + r"\s*,\s*" + NUM + r"\s*\)")
R2 = re.compile(r"Rect2\(\s*" + NUM + r"\s*,\s*" + NUM + r"\s*,\s*" + NUM + r"\s*,\s*" + NUM + r"\s*\)")


def f(v):
    s = ("%.2f" % v).rstrip("0").rstrip(".")
    if s in ("-0", ""):
        s = "0"
    return s + (".0" if "." not in s else "")


# The land frames (RealmLayout._frames, docs/world_aaa/basis.md): a point within a frame's radius belongs to that place and moves
# RIGIDLY with it (old + (new_centre - old_centre)); any other point spreads about the pivot. [old x, old z, radius, new x, new z]
def _sp(x, z):
    return (PX + (x - PX) * S, PZ + (z - PZ) * S)
OSS_D = (_sp(-74.0, 151.0)[0] + 74.0, _sp(-74.0, 151.0)[1] - 151.0)     # the Ossuary's frame (OssFrame.ORIGIN spread)
# the Glimmer Glade first: it sits 28 m from the spawn but is its own place and moves out whole (sp of its centre)
FRAMES = [(-28.0, 32.0, 16.0) + _sp(-28.0, 32.0), (0.0, 33.0, 30.0) + (0.0, 33.0)]     # then Hearthward (the square, the tavern, the near cottages) stays
for (fx, fz, fr) in [(72.0, 204.0, 34.0), (-206.0, 148.0, 54.0), (-127.0, -104.0, 54.0), (-86.0, -24.0, 62.0),
        (214.0, -132.0, 50.0), (242.0, 6.0, 22.0)]:
    FRAMES.append((fx, fz, fr) + _sp(fx, fz))
FRAMES.append((-9.0, 169.0, 72.0, -9.0 + OSS_D[0], 169.0 + OSS_D[1]))
USE_FRAMES = True


def frame_of(x, z):
    for f in FRAMES:
        if (x - f[0]) ** 2 + (z - f[1]) ** 2 <= f[2] ** 2:
            return f
    return None


def mp(x, z):
    x = float(x); z = float(z)
    f = frame_of(x, z) if USE_FRAMES else None
    if f:
        return (x + f[3] - f[0], z + f[4] - f[1])
    return _sp(x, z)


def spx(x):
    return PX + (float(x) - PX) * S


def spz(z):
    return PZ + (float(z) - PZ) * S


def rect_sub(m):
    x, z, w, h = float(m[1]), float(m[2]), float(m[3]), float(m[4])
    cx, cz = x + w / 2.0, z + h / 2.0
    fr = frame_of(cx, cz) if USE_FRAMES else None
    if fr:                                       # a place's own rect: moves rigidly, keeps its size
        return "Rect2(%s, %s, %s, %s)" % (f(x + fr[3] - fr[0]), f(z + fr[4] - fr[1]), m[3], m[4])
    return "Rect2(%s, %s, %s, %s)" % (f(spx(x)), f(spz(z)), f(w * S), f(h * S))


def main():
    a = sys.argv[1:]
    if not a or "--lines" not in a:
        print(__doc__)
        sys.exit(1)
    path = a[0]
    ranges = []
    for part in a[a.index("--lines") + 1].split(","):
        lo, _, hi = part.partition("-")
        ranges.append((int(lo), int(hi or lo)))
    kinds = set(a[a.index("--kinds") + 1].split(",")) if "--kinds" in a else {"v2", "v3", "rect"}
    dry = "--dry" in a
    global USE_FRAMES
    USE_FRAMES = "--no-frames" not in a
    lines = open(path).read().split("\n")
    n = 0
    for lo, hi in ranges:
        for i in range(lo - 1, min(hi, len(lines))):
            src = lines[i]
            out = src
            if "off" in kinds:
                out = V3.sub(lambda m: "Vector3(%s, %s, %s)" % (f(float(m[1]) * S), m[2], f(float(m[3]) * S)), out)
                out = V2.sub(lambda m: "Vector2(%s, %s)" % (f(float(m[1]) * S), f(float(m[2]) * S)), out)
            else:
                if "rect" in kinds:
                    out = R2.sub(rect_sub, out)
                if "v3" in kinds:
                    out = V3.sub(lambda m: "Vector3(%s, %s, %s)" % (f(mp(m[1], m[3])[0]), m[2], f(mp(m[1], m[3])[1])), out)
                if "v2" in kinds:
                    out = V2.sub(lambda m: "Vector2(%s, %s)" % (f(mp(m[1], m[2])[0]), f(mp(m[1], m[2])[1])), out)
            if out != src:
                n += 1
                print("%s:%d\n  - %s\n  + %s" % (path, i + 1, src.strip(), out.strip()))
                lines[i] = out
    if not dry:
        open(path, "w").write("\n".join(lines))
    print("SPREAD %s: %d lines %s" % (path, n, "(dry)" if dry else "changed"))


if __name__ == "__main__":
    main()
