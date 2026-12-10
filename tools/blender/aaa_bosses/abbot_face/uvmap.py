"""Rasterise a mesh's UV triangles into an id map (texel -> triangle), plus barycentric weights on demand."""
import numpy as np
def raster_ids(uv, I, size, cover=0.0):
    """tri id per texel (-1 none), texel centres inside the UV triangle (cover: expand by this many px)."""
    ids = np.full((size, size), -1, np.int32)
    over = 0
    U = uv * size
    for t in range(len(I)):
        a, b, c = U[I[t, 0]], U[I[t, 1]], U[I[t, 2]]
        x0 = int(np.floor(min(a[0], b[0], c[0]) - cover)); x1 = int(np.ceil(max(a[0], b[0], c[0]) + cover))
        y0 = int(np.floor(min(a[1], b[1], c[1]) - cover)); y1 = int(np.ceil(max(a[1], b[1], c[1]) + cover))
        x0 = max(x0, 0); y0 = max(y0, 0); x1 = min(x1, size - 1); y1 = min(y1, size - 1)
        if x1 < x0 or y1 < y0: continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-12: continue
        l0 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / den
        l1 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / den
        l2 = 1 - l0 - l1
        e = cover / max(np.sqrt(abs(den)), 1.0)
        m = (l0 >= -e) & (l1 >= -e) & (l2 >= -e)
        sub = ids[y0:y1 + 1, x0:x1 + 1]
        over += int(((sub >= 0) & m).sum())
        sub[m & (sub < 0)] = t
    return ids, over

def tri_texels(uv, tri, size, grow=0.0):
    """(ys, xs, l0, l1, l2) of the texels whose centres lie in one UV triangle (grow: barycentric slack, so the rim is covered)."""
    U = uv[tri] * size
    a, b, c = U
    x0 = max(int(np.floor(U[:, 0].min())) - 1, 0); x1 = min(int(np.ceil(U[:, 0].max())) + 1, size - 1)
    y0 = max(int(np.floor(U[:, 1].min())) - 1, 0); y1 = min(int(np.ceil(U[:, 1].max())) + 1, size - 1)
    gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
    den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
    if abs(den) < 1e-12: return None
    l0 = ((b[1] - c[1]) * (gx - c[0]) + (c[0] - b[0]) * (gy - c[1])) / den
    l1 = ((c[1] - a[1]) * (gx - c[0]) + (a[0] - c[0]) * (gy - c[1])) / den
    l2 = 1 - l0 - l1
    m = (l0 >= -grow) & (l1 >= -grow) & (l2 >= -grow)
    ys, xs = np.nonzero(m)
    return ys + y0, xs + x0, l0[m], l1[m], l2[m]
