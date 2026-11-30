"""Deduplicate the images embedded in GLBs (the assets audit ART-11, 30 Nov: 104 extracted PNGs under art/models were byte-identical
copies, ~69 MB, each its own texture in memory: the r37e_* iron, salt, plaster, ashlar and beam sets were embedded in five files).

Plain Python (no Blender), in place:
  python3 tools/blender/glb_share_images.py [--dry] [art/models/**.glb ...]      (no files: every GLB under art/models)

For every image embedded in a GLB whose bytes another GLB (or an earlier image of the same GLB) already embeds:
  - in the same file: its textures point at the first copy and the duplicate image goes;
  - in another file: the image becomes an external `uri` to the PNG the owning GLB extracts (Godot imports every GLB with
    gltf/embedded_image_handling=1: the owner keeps embedding it and writes `<owner stem>_<image name>.png` next to itself, whose
    .import already carries that texture's settings: normal map, compression). The owner is the first file in sorted order.
Then the BIN chunk is rewritten without the dropped bytes (buffer views re-packed, 4-byte aligned), and the PNGs Godot extracted for the
dropped images (same bytes, the file's own stem as prefix, no code reference) are deleted with their .import files.
Run Godot's import afterwards (the GLBs changed).
"""
import glob
import hashlib
import json
import os
import struct
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MODELS = os.path.join(ROOT, "art", "models")


def load(path):
    data = open(path, "rb").read()
    off = 12
    js = binc = None
    while off < len(data):
        cl, ct = struct.unpack_from("<II", data, off)
        off += 8
        chunk = data[off:off + cl]
        off += cl
        if ct == 0x4E4F534A:
            js = json.loads(chunk)
        elif ct == 0x004E4942:
            binc = chunk
    return js, binc


def save(path, js, binc):
    jb = json.dumps(js, separators=(",", ":")).encode()
    jb += b" " * ((4 - len(jb) % 4) % 4)
    bb = binc + b"\0" * ((4 - len(binc) % 4) % 4)
    total = 12 + 8 + len(jb) + 8 + len(bb)
    out = struct.pack("<III", 0x46546C67, 2, total) + struct.pack("<II", len(jb), 0x4E4F534A) + jb + struct.pack("<II", len(bb), 0x004E4942) + bb
    with open(path, "wb") as f:
        f.write(out)


def view_bytes(js, binc, vi):
    bv = js["bufferViews"][vi]
    o = bv.get("byteOffset", 0)
    return binc[o:o + bv["byteLength"]]


def repack(js, binc, drop_views):
    """Rewrite BIN without `drop_views`; renumber every bufferView reference."""
    keep = [i for i in range(len(js["bufferViews"])) if i not in drop_views]
    remap = {old: new for new, old in enumerate(keep)}
    out = bytearray()
    views = []
    for old in keep:
        bv = dict(js["bufferViews"][old])
        b = view_bytes(js, binc, old)
        while len(out) % 4:
            out += b"\0"
        bv["byteOffset"] = len(out)
        out += b
        views.append(bv)
    js["bufferViews"] = views
    for key in ("accessors", "images"):
        for a in js.get(key, []):
            if "bufferView" in a:
                a["bufferView"] = remap[a["bufferView"]]
            sp = a.get("sparse")
            if sp:
                sp["indices"]["bufferView"] = remap[sp["indices"]["bufferView"]]
                sp["values"]["bufferView"] = remap[sp["values"]["bufferView"]]
    if js.get("buffers"):
        js["buffers"][0]["byteLength"] = len(out)
    return bytes(out)


def main():
    a = sys.argv[1:]
    dry = "--dry" in a
    files = [f for f in a if f.endswith(".glb")] or sorted(glob.glob(os.path.join(MODELS, "**", "*.glb"), recursive=True))
    files = sorted(os.path.abspath(f) for f in files)
    owner = {}                                     # md5 -> (glb path, image name)
    plan = {}
    for f in files:
        js, binc = load(f)
        seen_here = {}
        for ii, im in enumerate(js.get("images", [])):
            if "bufferView" not in im:
                continue
            h = hashlib.md5(view_bytes(js, binc, im["bufferView"])).hexdigest()
            if h in seen_here:
                plan.setdefault(f, []).append((ii, "same", seen_here[h], h))
            elif h in owner:
                plan.setdefault(f, []).append((ii, "uri", owner[h], h))
            else:
                owner[h] = (f, im.get("name", "image%d" % ii))
                seen_here[h] = ii
    # the owner's extracted PNG for each shared md5: the file next to it, with its stem as prefix, whose bytes match
    def owner_png(h):
        f, _ = owner[h]
        stem = os.path.splitext(os.path.basename(f))[0]
        for p in sorted(glob.glob(os.path.join(os.path.dirname(f), stem + "_*.png"))):
            if hashlib.md5(open(p, "rb").read()).hexdigest() == h:
                return p
        return None
    saved = 0
    deleted = []
    for f, items in plan.items():
        js, binc = load(f)
        stem = os.path.splitext(os.path.basename(f))[0]
        mine = {}
        for p in glob.glob(os.path.join(os.path.dirname(f), stem + "_*.png")):
            mine.setdefault(hashlib.md5(open(p, "rb").read()).hexdigest(), []).append(p)
        drop_views = set()
        drop_images = []
        for ii, kind, ref, h in items:
            im = js["images"][ii]
            if kind == "uri":
                op = owner_png(h)
                if op is None:
                    print("  SKIP %s image %d: the owner %s has no extracted PNG (import it first)" % (os.path.basename(f), ii, os.path.basename(ref[0])))
                    continue
                drop_views.add(im["bufferView"])
                im.pop("bufferView")
                im["uri"] = os.path.relpath(op, os.path.dirname(f)).replace(os.sep, "/")
            else:
                drop_views.add(im["bufferView"])
                drop_images.append((ii, ref))
        # images dropped inside the file: textures point at the first copy, the list is renumbered
        if drop_images:
            gone = {ii: ref for ii, ref in drop_images}
            keep = [i for i in range(len(js["images"])) if i not in gone]
            renum = {old: new for new, old in enumerate(keep)}
            for t in js.get("textures", []):
                s = t.get("source")
                if s is not None:
                    t["source"] = renum[gone.get(s, s)]
                for ext in (t.get("extensions") or {}).values():
                    if isinstance(ext, dict) and "source" in ext:
                        ext["source"] = renum[gone.get(ext["source"], ext["source"])]
            js["images"] = [js["images"][i] for i in keep]
        before = len(binc)
        nb = repack(js, binc, drop_views)
        saved += before - len(nb)
        # the PNGs Godot extracted for what this file no longer embeds (never the shared owner copies)
        still = set()
        for im in js.get("images", []):
            if "bufferView" in im:
                still.add(hashlib.md5(view_bytes(js, nb, im["bufferView"])).hexdigest())
        owners = {owner_png(h) for h in owner}
        for ii, kind, ref, h in items:
            for p in mine.get(h, []):
                if h in still and p == sorted(mine[h])[0]:
                    continue                          # this file still embeds one copy: keep its first extracted file
                if p in owners or p in deleted:
                    continue
                deleted.append(p)
        print("%s %s: %d images shared, %.1f MB less" % ("DRY" if dry else "SHARED", os.path.relpath(f, ROOT), len(items), (before - len(nb)) / 1e6))
        if not dry:
            save(f, js, nb)
    for p in deleted:
        rel = os.path.relpath(p, ROOT)
        print("%s %s" % ("would delete" if dry else "deleted", rel))
        if not dry:
            os.remove(p)
            if os.path.exists(p + ".import"):
                os.remove(p + ".import")
    print("GLB bytes saved %.1f MB, extracted PNGs %s: %d" % (saved / 1e6, "to delete" if dry else "deleted", len(deleted)))


if __name__ == "__main__":
    main()
