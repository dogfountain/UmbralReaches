"""The model audit's verdict for one or more GLBs (docs/model_audit_2026-12-01.md's rules), from model_audit.py's json:
INVERTED (inverted faces >= 8 and >= 0.3 % of triangles), CUT-DAMAGED (a mesh under its reduce_baseline.json count by > 1.3x with
slivers >= 4 % or back faces >= 1.5 %), WHITE (a flat white COLOR_0 beside a real COLOR_1), OPEN (>= 1.5 % of rays see a back face),
FLOATING (a detached small piece), else CLEAN.

  python3 tools/blender/model_verdict.py art/models/x.glb ... [--audit]   (--audit runs model_audit.py on each first, one Blender each)
"""
import json
import os
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "shots", "model_audit")
BLENDER = "/Applications/Blender.app/Contents/MacOS/Blender"
BASE = json.load(open(os.path.join(ROOT, "tools", "blender", "reduce_baseline.json")))


def key(rel):
    return rel.replace("art/models/", "").replace("/", "__").replace(".glb", "")


def verdict(rel):
    rel_m = rel.replace("art/models/", "")
    d = json.load(open(os.path.join(OUT, key(rel) + ".json")))
    parts = d.get("parts", {})
    tris = sum(p.get("tris", 0) for p in parts.values())
    inv = sum(p.get("inverted_faces", 0) for p in parts.values())
    v = []
    if inv >= 8 and inv >= 0.003 * max(tris, 1):
        v.append("INVERTED")
    for nm, p in parts.items():
        b = BASE.get(rel_m + "/" + nm)
        if b and b > 1.3 * p.get("tris", 0) and (p.get("sliver_pct", 0) >= 4 or p.get("back_pct", 0) >= 1.5):
            v.append("CUT-DAMAGED")
            break
    if any(g.get("white_c0") and g.get("c1") for g in d.get("gltf", {}).values()):
        v.append("WHITE")
    if d.get("back_pct", 0) >= 1.5:
        v.append("OPEN")
    if d.get("floating"):
        v.append("FLOATING")
    return ("/".join(v) or "CLEAN"), tris, d.get("back_pct", 0), inv, d.get("floating", []), d.get("sheet")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    failed = 0
    for rel in args:
        if "--audit" in sys.argv:
            js = os.path.join(OUT, key(rel) + ".json")
            if os.path.exists(js):
                os.remove(js)                    # (a crashed audit must not leave the last run's verdict to be read as new)
            r = subprocess.run([BLENDER, "-b", "--factory-startup", "--python-exit-code", "1", "-P", os.path.join(ROOT, "tools", "blender", "model_audit.py"), "--",
                                rel, OUT], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            if r.returncode != 0 or not os.path.exists(js):
                print("VERDICT %-44s AUDIT FAILED (exit %d)" % (rel.replace("art/models/", ""), r.returncode))
                failed += 1
                continue
        try:
            vd, tris, back, inv, fl, sheet = verdict(rel)
        except (OSError, ValueError) as ex:
            print("VERDICT %-44s NO AUDIT (%s)" % (rel.replace("art/models/", ""), ex))
            failed += 1
            continue
        print("VERDICT %-44s %-28s tris %7d back %.2f%% inverted %d floating %s  %s" % (rel.replace("art/models/", ""), vd, tris, back, inv,
                                                                                         [f.get("part", f) if isinstance(f, dict) else f for f in fl][:4], sheet))
    sys.exit(1 if failed else 0)
