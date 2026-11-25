"""Mastering: set a piece's loudness to its role's LUFS target and keep every stem under one linked limiter.

The loudness is measured on the *reference* mix (the sum of the stems flagged ref, default all), one gain is applied to every stem
so their balance is the composer's, and the limiter's gain curve is computed on the sum of ALL stems and applied to each stem
(so the director can fade any combination in and the full stack never clips). Stingers and bosses are louder than beds."""
import numpy as np

import dsp
from dsp import SR

# integrated LUFS of the reference mix per role. Beds are meant to be felt more than heard. Bosses are mastered 6 dB hotter than they play: boss_themes.gd
# plays them at -9 dB, which would otherwise leave a boss quieter than the suite's combat (-25 LUFS); at -17 here they land at about -26 base and -23 with the high stem.
TARGETS = {"suite": -30.0, "region": -31.0, "stinger": -23.0, "boss": -17.0, "interior": -33.0, "rest": -32.0, "default": -28.0}
CEILING_DB = -1.5


def limiter_gain(x, ceiling_db=CEILING_DB, lookahead_ms=6.0, release_ms=180.0, sr=SR):
    """The gain curve (n,) a look-ahead peak limiter would apply to x (n, 2): never above 1, hits the ceiling exactly on a peak."""
    ceil = 10.0 ** (ceiling_db / 20.0)
    blk = max(1, int(0.001 * sr))
    n = x.shape[0]
    nb = int(np.ceil(n / blk))
    pk = np.abs(x).max(axis=1)
    pk = np.pad(pk, (0, nb * blk - n)).reshape(nb, blk).max(axis=1)
    need = np.minimum(1.0, ceil / np.maximum(pk, 1e-9))
    if need.min() >= 1.0:
        return np.ones(n, dtype=np.float32)
    la = max(1, int(lookahead_ms))
    padded = np.pad(need, (la, la), constant_values=1.0)
    g = np.lib.stride_tricks.sliding_window_view(padded, 2 * la + 1).min(axis=1)    # the lowest gain wanted within the look-ahead
    rel = np.exp(-1.0 / max(release_ms, 1.0))                                       # per 1 ms block
    out = np.empty_like(g)
    cur = 1.0
    for i in range(nb):                                                             # gain falls at once, climbs back slowly
        cur = min(g[i], cur + (1.0 - cur) * (1.0 - rel))
        out[i] = cur
    k = la + 1                                                                      # a short moving average: no audible step
    out = np.convolve(np.pad(out, (k // 2, k - 1 - k // 2), mode="edge"), np.ones(k) / k, mode="valid")[:nb]
    full = np.interp(np.arange(n), (np.arange(nb) + 0.5) * blk, out)
    # the smoothing can leave a peak a hair over: scale the whole curve down until the sum fits
    over = np.abs(x).max(axis=1) * full
    worst = float(over.max())
    if worst > ceil:
        full *= ceil / worst
    return full.astype(np.float32)


def master(stems, target_lufs, ref=None, ceiling_db=CEILING_DB):
    """-> (stems, report). stems {name: (n, 2)}; ref: the names whose sum sets the loudness (default all)."""
    names = list(stems)
    ref = ref or names
    mix_ref = sum(stems[n] for n in ref)
    before = dsp.lufs(mix_ref)
    gain_db = target_lufs - before if before > -100 else 0.0
    g = 10.0 ** (gain_db / 20.0)
    out = {n: stems[n] * g for n in names}
    total = sum(out.values())
    lim = limiter_gain(total, ceiling_db)
    reduced = float(-20 * np.log10(max(lim.min(), 1e-6)))
    out = {n: (out[n] * lim[:, None]).astype(np.float32) for n in names}
    after = dsp.lufs(sum(out[n] for n in ref))
    return out, {"lufs_before": round(before, 2), "gain_db": round(gain_db, 2), "lufs_after": round(after, 2),
                 "max_reduction_db": round(reduced, 2), "peak_db": round(float(20 * np.log10(max(np.abs(sum(out.values())).max(), 1e-9))), 2)}
