"""Read, edit and write a boss glb with numpy only (no Blender). Meshes are one primitive each (G_Body, G_Gear); attributes float32,
joints uint8/16, indices uint16/32. Edits replace whole attribute arrays; save() rebuilds the BIN chunk with every referenced view."""
import json, struct, numpy as np, sys
sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbread as G

class Glb:
    def __init__(self, path):
        self.js, self.bin = G.load(path)
        self.path = path
    def prim(self, name):
        node = next(n for n in self.js["nodes"] if "mesh" in n and n["name"] == name)
        return self.js["meshes"][node["mesh"]]["primitives"][0]
    def read(self, name):
        p = self.prim(name); a = {}
        for k, v in p["attributes"].items():
            a[k] = G.acc(self.js, self.bin, v)
        a["INDICES"] = G.acc(self.js, self.bin, p["indices"]).ravel().astype(np.int64).reshape(-1, 3)
        return a
    def write(self, name, a):
        """Replace the primitive's attributes/indices with arrays in `a` (same keys as read()). New accessors/views are appended."""
        p = self.prim(name)
        n = len(a["POSITION"])
        for k in list(p["attributes"].keys()):
            old = self.js["accessors"][p["attributes"][k]]
            arr = np.asarray(a[k])
            dt = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[old["componentType"]]
            if k == "JOINTS_0" and n and arr.max() > 255 and dt == np.uint8: dt = np.uint16; old["componentType"] = 5123
            arr = np.ascontiguousarray(arr.astype(dt))
            p["attributes"][k] = self._add(arr, old["type"], 34962, minmax=(k == "POSITION"), norm=old.get("normalized", False))
        idx = np.ascontiguousarray(a["INDICES"].reshape(-1))
        ct = 5123 if n < 65535 else 5125
        p["indices"] = self._add(idx.astype(np.uint16 if ct == 5123 else np.uint32), "SCALAR", 34963)
    def _add(self, arr, typ, target, minmax=False, norm=False):
        raw = arr.tobytes()
        pad = (-len(self.bin)) % 4
        self.bin = self.bin + b"\x00" * pad
        off = len(self.bin); self.bin += raw
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(raw), "target": target}
        self.js["bufferViews"].append(bv)
        ct = {np.dtype(np.float32): 5126, np.dtype(np.uint8): 5121, np.dtype(np.uint16): 5123, np.dtype(np.uint32): 5125}[arr.dtype]
        nc = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[typ]
        ac = {"bufferView": len(self.js["bufferViews"]) - 1, "componentType": ct, "count": int(arr.size // nc), "type": typ}
        if norm: ac["normalized"] = True
        if minmax:
            ac["min"] = [float(x) for x in arr.reshape(-1, nc).min(0)]; ac["max"] = [float(x) for x in arr.reshape(-1, nc).max(0)]
        self.js["accessors"].append(ac)
        return len(self.js["accessors"]) - 1
    def save(self, path):
        """Compact: keep only the accessors something references (meshes, skins, animations, morph targets), and only their views."""
        js = json.loads(json.dumps(self.js))
        ref = set()
        for m in js["meshes"]:
            for p in m["primitives"]:
                ref |= set(p["attributes"].values()); ref.add(p["indices"])
                for t in p.get("targets", []): ref |= set(t.values())
        for s_ in js.get("skins", []):
            if "inverseBindMatrices" in s_: ref.add(s_["inverseBindMatrices"])
        for an in js.get("animations", []):
            for sm in an["samplers"]: ref.add(sm["input"]); ref.add(sm["output"])
        order = sorted(ref)
        amap = {o: i for i, o in enumerate(order)}
        accs = [js["accessors"][o] for o in order]
        used = sorted({a["bufferView"] for a in accs if "bufferView" in a} | {i["bufferView"] for i in js.get("images", []) if "bufferView" in i})
        out = bytearray(); vmap = {}; views = []
        for i in used:
            bv = dict(self.js["bufferViews"][i])
            while len(out) % 4: out.append(0)
            off = bv.get("byteOffset", 0)
            vmap[i] = len(views)
            bv["byteOffset"] = len(out); out += self.bin[off:off + bv["byteLength"]]; views.append(bv)
        while len(out) % 4: out.append(0)
        for a in accs:
            if "bufferView" in a: a["bufferView"] = vmap[a["bufferView"]]
        for im in js.get("images", []):
            if "bufferView" in im: im["bufferView"] = vmap[im["bufferView"]]
        for m in js["meshes"]:
            for p in m["primitives"]:
                p["attributes"] = {k: amap[v] for k, v in p["attributes"].items()}; p["indices"] = amap[p["indices"]]
                if "targets" in p: p["targets"] = [{k: amap[v] for k, v in t.items()} for t in p["targets"]]
        for s_ in js.get("skins", []):
            if "inverseBindMatrices" in s_: s_["inverseBindMatrices"] = amap[s_["inverseBindMatrices"]]
        for an in js.get("animations", []):
            for sm in an["samplers"]: sm["input"] = amap[sm["input"]]; sm["output"] = amap[sm["output"]]
        js["accessors"] = accs; js["bufferViews"] = views
        js["buffers"] = [{"byteLength": len(out)}]
        j = json.dumps(js, separators=(",", ":")).encode()
        while len(j) % 4: j += b" "
        total = 12 + 8 + len(j) + 8 + len(out)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, total))
            f.write(struct.pack("<II", len(j), 0x4E4F534A)); f.write(j)
            f.write(struct.pack("<II", len(out), 0x004E4942)); f.write(bytes(out))
