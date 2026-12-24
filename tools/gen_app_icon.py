"""Paints the app's icon (ui/app_icon.png, 1024 px, macOS's rounded tile with its margin): the wanderer's lantern alight before
the Umbral, a black sun in a violet rim. Same painter as every other icon (tools/icon_kit/paint.py), only at 1024.
  python3 tools/gen_app_icon.py            (or through Blender's Python, as tools/gen_icons.py)"""
import os
import sys

os.environ["ICON_N"] = "1024"
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "icon_kit"))

import numpy as np  # noqa: E402
from paint import (N, PX, add, backdrop, bevel, blur, box, circle, fbm, finish, hex_rgb as C, mix, nz, over, save_png_rgba,  # noqa: E402
                   smooth, sparks, ss, stars, warp, x, y)


def icon():
    wx, wy = warp(0.006, 5, 7)
    img = backdrop(C("#07040f"), C("#120a22"), 20, cloud=C("#3b2080"), cloud_amt=0.5, scale=1.9)
    img = add(img, C("#cdbcff"), stars(12, 70, 0.7) * ss(0.3, -0.4, y))
    # the Umbral: a black sun, its rim torn by the light behind it
    cy, rad = -0.1, 0.63
    r, a = np.hypot(wx, wy - cy), np.arctan2(wy - cy, wx)
    out = np.maximum(r - rad, 0)
    rays = fbm(a * 3.2 + 9, r * 1.3, 31, 4)
    img = add(img, C("#6a3cff"), np.exp(-out / (0.05 + 0.28 * rays ** 2)) * (r > rad - 0.02) * 0.95)
    img = over(img, C("#050209") + C("#1c0f3c") * (nz(3.0, 8) * ss(0.0, rad, r))[..., None], smooth(r - rad, 3.0))
    img = add(img, C("#d3bcff"), np.exp(-np.abs(r - rad) / (0.008 + 0.016 * rays)) * (0.65 + 0.7 * rays))
    # far peaks, black against it, and the ground the lantern lights
    ridge = 0.5 - 0.26 * fbm(x * 2.1 + 4, x * 0 + 2, 44, 5) - 0.1 * np.abs(x) ** 1.5
    img = over(img, C("#0a0614") + C("#3a2470") * (np.exp(-np.maximum(y - ridge, 0) / 0.05) * 0.4)[..., None], smooth(ridge - y, 2.0))
    # the lantern's light
    d = np.hypot(x, (y - 0.12) * 0.9)
    img = add(img, C("#ff7a18"), np.exp(-(d / 0.36) ** 1.6) * 0.34)
    pool = np.exp(-((y - 0.83) / 0.1) ** 2 - (x / 0.62) ** 2)
    img = add(img, C("#ffa23c"), pool * (0.4 + 0.5 * nz(16, 61)) * 0.75)
    # the lantern: glass and flame
    iron, top, bot, lw = C("#17141c"), -0.16, 0.52, 0.32
    taper = 1 - 0.1 * ss(top, bot, y)
    body = np.maximum(np.abs(wx) - lw * taper, np.maximum(top - wy, wy - bot))
    f = np.hypot(x / 0.12, (y - 0.2) / 0.26)
    glass = C("#ff9d33") * (0.45 + 0.95 * np.exp(-np.hypot(x, y - 0.18) / 0.26))[..., None] * (0.86 + 0.28 * nz(7, 71))[..., None]
    img = over(img, glass + C("#ffe9b0") * (np.exp(-f ** 2) * 1.1)[..., None], smooth(body))
    lick = 0.018 * np.sin(y * 15 + 0.6) * ss(0.34, -0.06, y)
    half = 0.125 * np.sqrt(np.clip((0.385 - y) / 0.2, 0, 1)) * np.clip((y + 0.09) / 0.32, 0, 1) ** 0.75
    flame = np.where((y > -0.09) & (y < 0.385), np.abs(x - lick) - half, 1.0)
    img = over(img, C("#ffeeb0") * 1.7, np.clip(0.5 - flame / 0.024, 0, 1))

    def part(sd, w, warm):                              # a forged piece: lit from the upper left, warmed by the flame
        dd, sp, h = bevel(sd, w, relief=0.8)
        pit = 0.8 + 0.4 * nz(26, 90)
        col = iron * (0.4 + 2.6 * dd ** 1.6 * pit)[..., None] + C("#c9b0ff") * (sp * 0.5 * pit)[..., None] + C("#ff8a2c") * (warm * (0.08 + 0.6 * (1 - h) ** 1.5))[..., None]
        shade = np.clip(0.5 - (blur(sd, 9) - 0.012) / 0.05, 0, 1) * 0.45
        return over(over(img, C("#000000"), shade * smooth(sd - 0.05, 20)), col, smooth(sd))
    near = np.exp(-np.hypot(x, y - 0.18) / 0.28)
    for bx in (-1.0, 1.0):
        img = part(np.maximum(np.abs(wx - bx * lw * taper) - 0.036, np.maximum(top - wy, wy - bot)), 0.036, near * 0.9)
    img = part(np.maximum(np.abs(wx) - (0.1 - 0.5 * (bot - wy)), np.maximum(0.41 - wy, wy - bot)), 0.04, near * 0.8)     # the burner
    img = part(box(0, bot + 0.035, lw + 0.05, 0.05, wx, wy), 0.05, near * 0.7)
    img = part(box(0, bot + 0.12, lw * 0.72, 0.045, wx, wy), 0.045, near * 0.3)
    img = part(box(0, top - 0.015, lw + 0.085, 0.036, wx, wy), 0.036, near * 1.1)
    roof = np.maximum(np.abs(wx) - (0.085 + (np.clip((wy + 0.47) / 0.3, 0, 1) ** 1.35) * 0.28), np.maximum(-0.47 - wy, wy - top + 0.03))
    img = part(roof, 0.1, near * 0.5)
    img = part(box(0, -0.49, 0.105, 0.03, wx, wy), 0.03, near * 0.2)
    img = part(np.abs(circle(0, -0.635, 0.125, wx, wy)) - 0.024, 0.024, near * 0.2)
    img = add(img, C("#ffcf80"), sparks(46, 41, (-0.72, -0.5, 0.72, 0.85), (0.003, 0.008)) * 0.75)
    return finish(img, 4, grade=(1.03, 0.98, 0.98), exposure=1.55, vignette=0.45, bloom=0.42)


def tile(img):
    """macOS's tile: 824 px of the 1024 with a continuous corner, a soft shadow under it."""
    k = 1024 / 824
    sx, sy = np.abs(x) * k, np.abs(y) * k
    e = 5.0
    r = 1 - 0.36
    qx, qy = np.maximum(sx - r, 0) / 0.36, np.maximum(sy - r, 0) / 0.36
    corner = (qx ** (e / 2) + qy ** (e / 2)) ** (2 / e)
    sd = np.where((qx > 0) & (qy > 0), (corner - 1) * 0.36, np.maximum(sx, sy) - 1) / k
    mask = np.clip(0.5 - sd / (1.2 * PX), 0, 1)
    idx = np.clip(((np.arange(N) + 0.5 - N / 2) * k + N / 2).astype(int), 0, N - 1)
    pic = img[np.ix_(idx, idx)]
    pic = pic + (np.exp(-np.abs(sd + 0.006) / 0.004) * ss(0.6, -1.0, y) * 0.16)[..., None]       # the lit upper edge
    sh = np.roll(blur(mask, 12), 10, axis=0) * 0.45 * (1 - mask)
    return np.dstack([np.clip(pic, 0, 1) * mask[..., None], mask + sh])


if __name__ == "__main__":
    out = tile(icon())
    out[..., :3] = out[..., :3] / np.maximum(out[..., 3:], 1e-4)
    save_png_rgba(os.path.join(HERE, "..", "ui", "app_icon.png"), out, 1024)
    print("ui/app_icon.png")
