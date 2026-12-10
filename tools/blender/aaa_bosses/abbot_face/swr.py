"""A tiny software renderer for glb review (no Blender, no GPU): z-buffered, perspective, textured or flat, with back faces shown.
   Mesh arrays come from glbread; used for fast geometry/UV checks while the capture queue is long. Not an engine still."""
import numpy as np, subprocess, os, struct, zlib

def look_at(eye, at, up=(0, 1, 0)):
    eye = np.asarray(eye, float); at = np.asarray(at, float); up = np.asarray(up, float)
    f = at - eye; f /= np.linalg.norm(f)
    r = np.cross(f, up)
    if np.linalg.norm(r) < 1e-6: r = np.cross(f, (0, 0, 1))
    r /= np.linalg.norm(r); u = np.cross(r, f)
    return eye, r, u, f

def render(P, I, W=700, H=700, eye=(0, 1, 5), at=(0, 1, 0), up=(0, 1, 0), fov=35.0, uv=None, tex=None, N=None, mode="tex", bg=(77, 92, 107),
           light=(0.4, 0.8, 0.5), tri_col=None, backcol=(200, 0, 120), cull=False, ortho=None, tid=None, texs=None, hide=None):
    eye, r, u, f = look_at(eye, at, up)
    Q = P - eye
    x = Q @ r; y = Q @ u; z = Q @ f
    if ortho is None:
        t = np.tan(np.radians(fov) / 2)
        sx = x / np.maximum(z, 1e-3) / t; sy = y / np.maximum(z, 1e-3) / t
    else:
        sx = x / ortho; sy = y / ortho
    X = (sx * 0.5 + 0.5) * W; Y = (0.5 - sy * 0.5) * H
    zb = np.full((H, W), np.inf); img = np.empty((H, W, 3), np.float32); img[:] = bg
    light = np.asarray(light, float); light /= np.linalg.norm(light)
    A, B, C = P[I[:, 0]], P[I[:, 1]], P[I[:, 2]]
    fn = np.cross(B - A, C - A); fn /= np.maximum(np.linalg.norm(fn, axis=1)[:, None], 1e-20)
    facing = (fn * (eye - A)).sum(1) > 0     # CCW outward faces the eye
    order = np.arange(len(I))
    for ti in order:
        i0, i1, i2 = I[ti]
        if z[i0] < 0.05 or z[i1] < 0.05 or z[i2] < 0.05: continue
        x0, x1, x2 = X[i0], X[i1], X[i2]; y0, y1, y2 = Y[i0], Y[i1], Y[i2]
        xmin = int(max(np.floor(min(x0, x1, x2)), 0)); xmax = int(min(np.ceil(max(x0, x1, x2)), W - 1))
        ymin = int(max(np.floor(min(y0, y1, y2)), 0)); ymax = int(min(np.ceil(max(y0, y1, y2)), H - 1))
        if xmin > xmax or ymin > ymax: continue
        den = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(den) < 1e-9: continue
        if cull and not facing[ti]: continue
        gx, gy = np.meshgrid(np.arange(xmin, xmax + 1) + 0.5, np.arange(ymin, ymax + 1) + 0.5)
        l0 = ((y1 - y2) * (gx - x2) + (x2 - x1) * (gy - y2)) / den
        l1 = ((y2 - y0) * (gx - x2) + (x0 - x2) * (gy - y2)) / den
        l2 = 1 - l0 - l1
        m = (l0 >= -0.02) & (l1 >= -0.02) & (l2 >= -0.02)
        if not m.any(): continue
        zz = l0 * z[i0] + l1 * z[i1] + l2 * z[i2]
        sub = zb[ymin:ymax + 1, xmin:xmax + 1]
        m &= zz < sub
        if not m.any(): continue
        if hide is not None and hide[ti]: continue
        if mode == "tex" and (texs is not None or tex is not None) and uv is not None:
            tex = texs[tid[ti]] if texs is not None else tex
            u_ = l0 * uv[i0, 0] + l1 * uv[i1, 0] + l2 * uv[i2, 0]; v_ = l0 * uv[i0, 1] + l1 * uv[i1, 1] + l2 * uv[i2, 1]
            th, tw = tex.shape[:2]
            col = tex[np.clip((v_ * th).astype(int), 0, th - 1), np.clip((u_ * tw).astype(int), 0, tw - 1)].astype(np.float32)
        elif mode == "comp" and tri_col is not None:
            col = np.broadcast_to(np.asarray(tri_col[ti], np.float32), gx.shape + (3,))
        else:
            col = np.full(gx.shape + (3,), 190, np.float32)
        if N is not None:
            nn = (l0[..., None] * N[i0] + l1[..., None] * N[i1] + l2[..., None] * N[i2])
            nn /= np.maximum(np.linalg.norm(nn, axis=-1, keepdims=True), 1e-9)
            lam = np.clip((nn * light).sum(-1), 0, 1)
        else:
            lam = np.clip((fn[ti] * light).sum(), 0, 1) * np.ones(gx.shape)
        if not facing[ti]:
            col = np.broadcast_to(np.asarray(backcol, np.float32), gx.shape + (3,)) * (0.55 + 0.45 * np.abs(lam)[..., None])
        else:
            col = col * (0.32 + 0.78 * lam[..., None])
        s2 = img[ymin:ymax + 1, xmin:xmax + 1]
        s2[m] = np.clip(col[m], 0, 255); sub[m] = zz[m]
    return img.astype(np.uint8)

def save_png(img, path):
    h, w = img.shape[:2]
    raw = b"".join(b"\x00" + img[y].tobytes() for y in range(h))
    def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))
