import json, struct, numpy as np
def load(path):
    b = open(path, "rb").read()
    magic, ver, ln = struct.unpack("<4sII", b[:12])
    off = 12; js = None; bin_ = None
    while off < ln:
        cl, ct = struct.unpack("<II", b[off:off+8]); data = b[off+8:off+8+cl]; off += 8 + cl
        if ct == 0x4E4F534A: js = json.loads(data)
        elif ct == 0x004E4942: bin_ = data
    return js, bin_
CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
def acc(js, bin_, i):
    a = js["accessors"][i]; bv = js["bufferViews"][a["bufferView"]]
    dt = np.dtype(CT[a["componentType"]]); n = NC[a["type"]]
    stride = bv.get("byteStride", dt.itemsize * n)
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    if stride == dt.itemsize * n:
        arr = np.frombuffer(bin_, dt, a["count"] * n, start).reshape(a["count"], n)
    else:
        arr = np.stack([np.frombuffer(bin_, dt, n, start + k * stride) for k in range(a["count"])])
    return arr.copy()

import subprocess, os
def img(path, tmp="/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC/tmp"):
    """RGB uint8 array (h, w, 3) top-down, via sips -> bmp."""
    import hashlib
    out = os.path.join(tmp, hashlib.md5(os.path.abspath(path).encode()).hexdigest()[:10] + "_" + os.path.basename(path) + ".bmp")
    if not os.path.exists(out) or os.path.getmtime(out) < os.path.getmtime(path):
        subprocess.run(["sips", "-s", "format", "bmp", path, "--out", out], check=True, capture_output=True)
    b = open(out, "rb").read()
    off = int.from_bytes(b[10:14], "little"); w = int.from_bytes(b[18:22], "little", signed=True); h = int.from_bytes(b[22:26], "little", signed=True)
    bpp = int.from_bytes(b[28:30], "little"); assert bpp in (24, 32), bpp
    bp = bpp // 8; row = (w * bp + 3) // 4 * 4
    a = np.frombuffer(b, np.uint8, count=row * abs(h), offset=off).reshape(abs(h), row)[:, :w * bp].reshape(abs(h), w, bp)
    a = a[:, :, [2, 1, 0]] if bp == 3 else a[:, :, [2, 1, 0, 3]]
    if h > 0: a = a[::-1]
    return a
