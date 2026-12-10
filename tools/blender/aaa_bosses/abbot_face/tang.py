import numpy as np
def welded_normals(P, I, tol=1e-5):
    key = np.round(P / tol).astype(np.int64); _, inv = np.unique(key, axis=0, return_inverse=True); inv = inv.ravel()
    fn = np.cross(P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]])      # area weighted
    acc = np.zeros((inv.max() + 1, 3))
    for k in range(3): np.add.at(acc, inv[I[:, k]], fn)
    n = acc[inv]; return n / np.maximum(np.linalg.norm(n, axis=1)[:, None], 1e-12), inv
def tangents(P, I, UV, N, vflip=False):
    """per-vertex tangent (xyz) + handedness w, accumulated per vertex (not welded): the glTF/mikk convention (v up in the tangent frame when vflip)"""
    uv = UV.copy()
    if vflip: uv[:, 1] = 1 - uv[:, 1]
    e1 = P[I[:, 1]] - P[I[:, 0]]; e2 = P[I[:, 2]] - P[I[:, 0]]
    du1 = uv[I[:, 1], 0] - uv[I[:, 0], 0]; dv1 = uv[I[:, 1], 1] - uv[I[:, 0], 1]
    du2 = uv[I[:, 2], 0] - uv[I[:, 0], 0]; dv2 = uv[I[:, 2], 1] - uv[I[:, 0], 1]
    det = du1 * dv2 - du2 * dv1; r = np.where(np.abs(det) > 1e-14, 1 / np.where(np.abs(det) > 1e-14, det, 1), 0)
    T = (e1 * dv2[:, None] - e2 * dv1[:, None]) * r[:, None]; B = (e2 * du1[:, None] - e1 * du2[:, None]) * r[:, None]
    tt = np.zeros_like(P); bb = np.zeros_like(P)
    for k in range(3): np.add.at(tt, I[:, k], T); np.add.at(bb, I[:, k], B)
    tt = tt - N * (tt * N).sum(1)[:, None]; tt /= np.maximum(np.linalg.norm(tt, axis=1)[:, None], 1e-12)
    w = np.where((np.cross(N, tt) * bb).sum(1) < 0, -1.0, 1.0)
    return tt, w
