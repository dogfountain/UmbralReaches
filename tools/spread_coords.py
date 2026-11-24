#!/usr/bin/env python3
"""Spread authored WORLD coordinates 1.5x about the spawn (docs/world_aaa/basis.md, Luke 24 Nov).

    tools/spread_coords.py FILE --lines A-B[,C-D...] [--kinds v2,v3,rect,num_x,num_z,off] [--dry]

Rewrites, on the given lines only, each literal:
    Vector2(x, z)          -> Vector2(sp(x), sp(z))
    Vector3(x, y, z)       -> Vector3(sp(x), y, sp(z))          (y, a height, is kept)
    Rect2(x, z, w, h)      -> Rect2(sp(x), sp(z), w*1.5, h*1.5)
    off  (an OFFSET literal, e.g. Endgame.O): Vector2/Vector3 x and z times 1.5, no pivot
sp(v) = PIVOT + (v - PIVOT) * 1.5 with PIVOT = (0, 33) (the spawn brazier). Only literals whose components are plain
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


def spx(x):
    return PX + (float(x) - PX) * S


def spz(z):
    return PZ + (float(z) - PZ) * S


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
                    out = R2.sub(lambda m: "Rect2(%s, %s, %s, %s)" % (f(spx(m[1])), f(spz(m[2])), f(float(m[3]) * S), f(float(m[4]) * S)), out)
                if "v3" in kinds:
                    out = V3.sub(lambda m: "Vector3(%s, %s, %s)" % (f(spx(m[1])), m[2], f(spz(m[3]))), out)
                if "v2" in kinds:
                    out = V2.sub(lambda m: "Vector2(%s, %s)" % (f(spx(m[1])), f(spz(m[2]))), out)
            if out != src:
                n += 1
                print("%s:%d\n  - %s\n  + %s" % (path, i + 1, src.strip(), out.strip()))
                lines[i] = out
    if not dry:
        open(path, "w").write("\n".join(lines))
    print("SPREAD %s: %d lines %s" % (path, n, "(dry)" if dry else "changed"))


if __name__ == "__main__":
    main()
