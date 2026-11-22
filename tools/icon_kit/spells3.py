"""Learned spell icons, Destiny-inspired pass: storm (chain lightning), knives (a fan of void blades)."""
import numpy as np

from paint import *  # noqa: F401,F403
from registry import recipe

C = hex_rgb


def _jag(ax, ay, bx, by, seed, n=9, amp=0.09):
    """A jagged lightning polyline from a to b."""
    rng = np.random.default_rng(seed)
    pts = []
    for i in range(n + 1):
        t = i / n
        px = ax + (bx - ax) * t
        py = ay + (by - ay) * t
        if 0 < i < n:
            nx, ny = -(by - ay), (bx - ax)
            ln = max(np.hypot(nx, ny), 1e-6)
            k = rng.uniform(-amp, amp)
            px += nx / ln * k
            py += ny / ln * k
        pts.append((px, py))
    return pts


@recipe("spell", "storm")
def storm():
    img = backdrop(C("#04060f"), C("#0a1230"), 140, cloud=C("#2a3c8c"), cloud_amt=0.7, scale=2.0,
                   centre=(-0.1, -0.2), centre_col=C("#5c7cff") * 0.55, centre_r=0.75)
    img = add(img, C("#cfe0ff"), stars(141, 40, 0.4))
    # the main stroke from the staff head (top left) to the struck foe (bottom right), and its leaps
    main = _jag(-0.75, -0.8, 0.15, 0.2, 7, 10, 0.12)
    leap1 = _jag(0.15, 0.2, 0.75, -0.05, 11, 6, 0.1)
    leap2 = _jag(0.15, 0.2, 0.45, 0.8, 13, 6, 0.1)
    for pts, w in ((main, 1.0), (leap1, 0.75), (leap2, 0.65)):
        d = polyline(pts)
        img = add(img, C("#4f6bff"), np.exp(-d / 0.09) * 0.55 * w)
        img = add(img, C("#9fb8ff"), np.exp(-d / 0.025) * 0.9 * w)
        img = add(img, C("#ffffff"), np.exp(-d / 0.007) * 1.4 * w)
    # thin branches crackling off the main stroke
    for k, (px, py) in enumerate(main[2:8:2]):
        br = _jag(px, py, px + 0.25 * (1 if k % 2 else -0.6), py + 0.25, 20 + k, 4, 0.05)
        d = polyline(br)
        img = add(img, C("#b8c8ff"), np.exp(-d / 0.012) * 0.6)
    # the strike: a white-hot burst on the foe
    r = np.hypot(x - 0.15, y - 0.2)
    img = add(img, C("#e8eeff"), np.exp(-r / 0.08) * 1.2)
    img = add(img, C("#6f8cff"), np.exp(-r / 0.25) * 0.5)
    img = add(img, C("#dfe8ff"), sparks(30, 142, (-0.2, -0.15, 0.55, 0.55), (0.003, 0.008)) * 0.9)
    return finish(img, 14, grade=(0.95, 1.0, 1.08))


@recipe("spell", "knives")
def knives():
    img = backdrop(C("#07040f"), C("#160a2a"), 150, cloud=C("#4a2a8c"), cloud_amt=0.6, scale=2.4,
                   centre=(0.0, 0.55), centre_col=C("#8a5cff") * 0.55, centre_r=0.7)
    img = add(img, C("#e2d6ff"), stars(151, 36, 0.45))
    # five blades fanning up and out from the sweep at the bottom
    for i in range(5):
        a = np.deg2rad(-50 + 25 * i)
        dx, dy = np.sin(a), -np.cos(a)
        bx, by = 0.0 + dx * 0.12, 0.72 + dy * 0.12
        tx, ty = 0.0 + dx * 0.98, 0.72 + dy * 0.98
        # a long diamond: distance to the axis minus a width that swells and tapers to the tip
        ax, ay = x - bx, y - by
        L = np.hypot(tx - bx, ty - by)
        ux, uy = (tx - bx) / L, (ty - by) / L
        t = np.clip((ax * ux + ay * uy) / L, 0, 1)
        perp = np.abs(ax * -uy + ay * ux)
        width = 0.055 * np.sin(np.pi * np.clip(t * 1.15, 0, 1)) ** 0.7 + 0.004
        sd = perp - width
        sd = np.where((ax * ux + ay * uy) < 0, 9.0, sd)
        # the smoky trail behind each blade
        trail = np.exp(-perp / 0.06) * ss(0.0, 0.5, 1 - t) * 0.35 * (0.6 + 0.4 * nz(5, 152 + i))
        img = add(img, C("#5a2aa8"), trail)
        img = add(img, C("#9a6cff"), np.exp(-np.maximum(sd, 0) / 0.05) * 0.6)
        d, sp, h = bevel(sd, 0.03, relief=0.8)
        body = mix(C("#1a0b3a"), C("#b48cff"), d) + C("#ffffff") * sp[..., None] * 0.8
        img = over(img, body, smooth(sd))
        img = add(img, C("#f4ecff"), np.exp(-np.abs(sd) / 0.006) * 0.9)
    # the sweep: an arc of light along the bottom
    r = np.hypot(x - 0.0, y - 1.05)
    arc = np.exp(-np.abs(r - 0.5) / 0.02) * ss(0.95, 0.4, y)
    img = add(img, C("#d6c2ff"), arc * 0.9)
    img = add(img, C("#e7dcff"), sparks(26, 153, (-0.8, -0.9, 0.8, 0.3), (0.003, 0.008)) * 0.8)
    return finish(img, 15, grade=(1.02, 0.96, 1.08))
