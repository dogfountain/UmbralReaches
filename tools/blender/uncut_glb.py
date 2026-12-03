"""Undo the 10x cut on static GLBs (1 Dec, docs/model_audit_2026-12-01.md): every mesh still under its pre-cut triangle count
(tools/blender/reduce_baseline.json) gets its authored geometry back from the newest git version of the file that still had it,
spliced into the CURRENT file (glb_splice.py: nodes, materials, extras, colliders and every other mesh stay as they are now).
That geometry is the build script's own output before the export hook cut it, so this is the rebuild for files whose script no
longer runs or builds other agents' files too. Skinned files are left alone (the hook still cuts skinned bodies). Pure Python.
Then the colour slot (W53): a primitive whose COLOR_0 is plain white while COLOR_1 carries the built tone gets the two swapped
(the game reads COLOR_0).

  python3 tools/blender/uncut_glb.py art/models/props/ss_barrow.glb ...     (needs the old versions in the local LFS store)
"""
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_splice  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))


def tris_by_node(data):
    j, _b = glb_splice.parse(data)
    out = {}
    for n in j.get("nodes", []):
        if "mesh" in n:
            out[n.get("name")] = sum(j["accessors"][p["indices"] if "indices" in p else p["attributes"]["POSITION"]]["count"] // 3
                                     for p in j["meshes"][n["mesh"]]["primitives"])
    return out, j


# the 25 Nov reduce commits (buildings, props, rocks, wanderer): the only commits allowed to have changed a cut mesh
CUT_COMMITS = ("ef32449a", "25f29d6e", "ba6761b7", "b40d310d")


def shape(data, names):
    """Per mesh node in `names`: triangles and the world box to the millimetre."""
    j, b = glb_splice.parse(data)
    w = glb_splice.world_matrices(j)
    out = {}
    for i, n in enumerate(j.get("nodes", [])):
        if "mesh" in n and n.get("name") in names:
            lo, hi = glb_splice.mesh_box(j, b, n["mesh"], w[i])
            tris = sum(j["accessors"][p["indices"] if "indices" in p else p["attributes"]["POSITION"]]["count"] // 3
                       for p in j["meshes"][n["mesh"]]["primitives"])
            out[n.get("name")] = (tris, [round(x, 3) for x in lo + hi])
    return out


def old_versions(rel):
    path = "art/models/" + rel
    revs = subprocess.run(["git", "log", "--format=%H", "--", path], capture_output=True, text=True, cwd=ROOT).stdout.split()
    for h in revs:
        ptr = subprocess.run(["git", "show", h + ":" + path], capture_output=True, cwd=ROOT).stdout
        data = subprocess.run(["git", "lfs", "smudge"], input=ptr, capture_output=True, cwd=ROOT).stdout if ptr else b""
        if data[:4] == b"glTF":
            yield h, data


def uncut(rel, baseline):
    path = os.path.join(ROOT, "art", "models", rel)
    cur_b = open(path, "rb").read()
    cur, j = tris_by_node(cur_b)
    if j.get("skins"):
        return "skinned: left to the hook's cut"
    # sculpted rock (mossy_platform's 112 boulders: 880k triangles whole) collapses cleanly; only built forms are restored
    cut = {o: b for o, b in baseline.get(rel, {}).items() if o in cur and cur[o] < 0.9 * b and "rock" not in o.lower()}
    if not cut:
        return "not cut"
    # TC10: a version is only a source if every step from it to the working file is the 25 Nov cut or left the cut meshes'
    # shape alone; a later re-export (sky_chain_anchor's 29 Nov grounding, cut again by the hook) stops the walk
    newer, newer_h = cur_b, "the working tree"
    for h, data in old_versions(rel):
        if not newer_h.startswith(CUT_COMMITS) and shape(data, cut) != shape(newer, cut):
            return "RE-EXPORTED after the cut (%s): rebuild it from its script; an older version would lose that shape" % newer_h[:9]
        newer, newer_h = data, h
        t, _ = tris_by_node(data)
        if all(t.get(o, 0) >= 0.98 * b for o, b in cut.items()):
            out, report = glb_splice.splice(cur_b, data, only=set(cut))
            kept = [r for r in report if "(kept)" in r]
            glb_splice.write_safe(path, out)
            after, _ = tris_by_node(out)
            return "restored from %s: %s%s" % (h[:9], ", ".join("%s %d->%d" % (o, cur[o], after.get(o, 0)) for o in sorted(cut)),
                                               ("; KEPT " + "; ".join(kept)) if kept else "")
    return "NO uncut version in history"


def colour_slot(path):
    """Swap COLOR_0 and COLOR_1 where COLOR_0 is a flat white and COLOR_1 varies; returns the primitives swapped."""
    j, binb = glb_splice.parse(open(path, "rb").read())

    def vals(i):
        a = j["accessors"][i]
        v = glb_splice.acc_values(j, binb, i)
        d = 1.0 if a["componentType"] == 5126 else (255.0 if a["componentType"] == 5121 else 65535.0)
        return [x / d for x in v]
    n = 0
    for m in j.get("meshes", []):
        for p in m["primitives"]:
            a = p["attributes"]
            if "COLOR_0" in a and "COLOR_1" in a:
                v0, v1 = vals(a["COLOR_0"]), vals(a["COLOR_1"])
                if v0 and min(v0) > 0.98 and v1 and max(v1) - min(v1) > 0.02:
                    a["COLOR_0"], a["COLOR_1"] = a["COLOR_1"], a["COLOR_0"]
                    n += 1
    if n:
        glb_splice.write_safe(path, glb_splice.build(j, binb))
    return n


def main():
    raw = json.load(open(os.path.join(HERE, "reduce_baseline.json")))
    baseline = {}
    for k, v in raw.items():
        f, o = k.rsplit("/", 1)
        baseline.setdefault(f, {})[o] = v
    failed = 0
    for p in sys.argv[1:]:
        rel = os.path.relpath(os.path.abspath(p), os.path.join(ROOT, "art", "models"))
        try:
            print("UNCUT", rel, uncut(rel, baseline))
            n = colour_slot(os.path.join(ROOT, "art", "models", rel))
            if n:
                print("COLOUR", rel, "COLOR_0 <-> COLOR_1 on %d primitives" % n)
        except Exception as ex:  # one bad file does not stop the rest
            print("UNCUT", rel, "FAILED", ex)
            failed += 1
    return failed


sys.exit(1 if main() else 0)
