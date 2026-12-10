import numpy as np
def laplace_fill(img, mask, iters=2500):
    """Fill mask (True) texels of img (h,w,c float) by diffusing the surrounding unmasked values in (Jacobi, 4-neighbour)."""
    h, w, c = img.shape
    f = img.astype(np.float64).copy()
    m = mask.astype(bool)
    # start: the mean of the unmasked
    f[m] = f[~m].mean(0)
    for it in range(iters):
        p = np.pad(f, ((1, 1), (1, 1), (0, 0)), mode="edge")
        avg = 0.25 * (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:])
        f[m] = avg[m]
    return f
def grow(mask, r):
    m = mask.copy()
    for _ in range(r):
        n = m.copy(); n[1:] |= m[:-1]; n[:-1] |= m[1:]; n[:, 1:] |= m[:, :-1]; n[:, :-1] |= m[:, 1:]; m = n
    return m

def dilate(img, valid, iters=8):
    """Push the island colours outward `iters` texels into the empty margin (so a mip or a filtered edge never reads the black or flat
    background). img (h,w,c) uint8, valid (h,w) bool: texels that belong to an island. Returns the new image and the grown valid mask."""
    img = img.astype(np.float32).copy(); v = valid.copy()
    h, w = v.shape
    for _ in range(iters):
        acc = np.zeros_like(img); cnt = np.zeros((h, w), np.float32)
        for dy, dx in ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (-1, 1), (1, -1), (1, 1)):
            vs = np.roll(v, (dy, dx), axis=(0, 1)); xs = np.roll(img, (dy, dx), axis=(0, 1))
            acc += xs * vs[..., None]; cnt += vs
        new = (~v) & (cnt > 0)
        if not new.any(): break
        img[new] = acc[new] / cnt[new][:, None]
        v |= new
    return np.clip(img + 0.5, 0, 255).astype(np.uint8), v
