"""Texture IO without PIL: load via glbread.img (sips -> bmp), save JPEG (BMP -> sips jpeg q92, ICC cut out) or PNG (swr.save_png)."""
import sys, os, subprocess, struct, numpy as np
sys.path.insert(0, "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC")
import glbread as G, swr
TMP = "/private/tmp/claude-501/s/139863617463/scratchpad/agents/FC/tmp"
def load(path): return G.img(path)
def _bmp(a, path):
    h, w, c = a.shape; assert c == 3
    row = (w * 3 + 3) // 4 * 4
    px = np.zeros((h, row), np.uint8)
    px[:, :w * 3] = a[::-1][:, :, ::-1].reshape(h, w * 3)
    hdr = b"BM" + struct.pack("<IHHI", 54 + px.size, 0, 0, 54) + struct.pack("<IiiHHIIiiII", 40, w, h, 1, 24, 0, px.size, 2835, 2835, 0, 0)
    open(path, "wb").write(hdr + px.tobytes())
def drop_icc(path):
    b = open(path, "rb").read()
    i, out = 2, [b[:2]]
    while i + 4 <= len(b) and b[i] == 0xFF and b[i + 1] != 0xDA:
        n = int.from_bytes(b[i + 2:i + 4], "big")
        if not (b[i + 1] == 0xE2 and b[i + 4:i + 15] == b"ICC_PROFILE"): out.append(b[i:i + 2 + n])
        i += 2 + n
    out.append(b[i:]); open(path, "wb").write(b"".join(out))
def save_jpg(a, path, q=92):
    t = os.path.join(TMP, "_w.bmp"); _bmp(np.ascontiguousarray(a[..., :3]), t)
    subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", str(q), t, "--out", path], check=True, capture_output=True)
    drop_icc(path)
def save_png(a, path): swr.save_png(np.ascontiguousarray(a[..., :3]), path)
def markers(path):
    b = open(path, "rb").read(); i = 2; r = []
    while i + 4 <= len(b) and b[i] == 0xFF and b[i + 1] != 0xDA:
        n = int.from_bytes(b[i + 2:i + 4], "big"); r.append((hex(b[i + 1]), n, b[i + 4:i + 14])); i += 2 + n
    return r
if __name__ == "__main__":
    p = "/Users/luke/Developer/UmbralReaches/art/models/bosses/ascended_warden/ascended_warden_gear_albedo.jpg"
    a = load(p); save_jpg(a, TMP + "/rt.jpg"); b = load(TMP + "/rt.jpg")
    print("diff mean", np.abs(a.astype(int) - b).mean(), "max", np.abs(a.astype(int) - b).max())
    print("orig markers", markers(p)); print("new markers", markers(TMP + "/rt.jpg")); print(os.path.getsize(p), os.path.getsize(TMP + "/rt.jpg"))
