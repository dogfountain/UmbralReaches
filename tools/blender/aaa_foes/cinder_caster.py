"""The Cinder Caster (core/enemy/cinder_caster.gd): a bell-founder's hollowed from the Founder's Pits, heavy and
soot-black. Its build is its old recipe's (aaa_chars/cinder_caster.py); the shoulders and upper back crusted in cooled
slag cracked through with ember (painted on the skin, lit), a burnt leather kilt over torn breeches, and from its old
model the apron's bib and straps, the forearm guards, the smoked goggles on the brow, the iron cradle round the throat
(spitter.gd's sac hangs on Prop_sac) and the ladle of molten slag in the right fist (on Prop_hand_r)."""
import os
import sys

import bpy
import numpy as np

sys.path.append(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "aaa_chars"))      # (the old recipe imports robed)
from aaa_foes import _carried as K  # noqa: E402

LEATHER = (0.17, 0.11, 0.075)
SPEC = {
    "skin": "middleage_caucasian_male", "flesh": (0.115, 0.1, 0.095), "bruise": (0.17, 0.07, 0.045), "glow": (1.0, 0.38, 0.08),
    "body": 0.42, "claws": 0.02, "prop_ref": "Hips", "clear": ("G_Apron",), "under": ("G_Breeches",),
    "props": ("G_Bib", "G_Straps", "G_Guards", "G_Goggles", "G_Cradle", "G_Ladle", "G_Molten"),
    "pieces": [("Breeches", "toigo_wool_pants", 0.4, (0.13, 0.105, 0.08), "hide", ("calf_l", -0.1)),
               ("Apron", "toigo_long_full_skirt", 0.6, LEATHER, "skirt", ("calf_l", 0.02))],
}


def skin(c):
    """The slag: a crust over the shoulders, the nape and the upper back, broken into plates; ember in the cracks between
    them. Burnt patches up the forearms."""
    p, P, smooth, fbm = c["p"], c["P"], c["smooth"], c["fbm"]
    sz = P["upperarm_l"].z
    cap = np.maximum(np.exp(-(np.linalg.norm(p - np.array(P["upperarm_l"]), axis=1) / 0.12) ** 2),
                     np.exp(-(np.linalg.norm(p - np.array(P["upperarm_r"]), axis=1) / 0.12) ** 2))
    back = smooth(P["spine_03"].y - 0.01, P["spine_03"].y + 0.05, p[:, 1]) * smooth(sz - 0.3, sz - 0.14, p[:, 2])
    m = np.maximum(cap, back) * smooth(P["head"].z + 0.03, P["head"].z - 0.03, p[:, 2])
    crust = smooth(0.42, 0.58, m + 0.45 * (fbm(p, 14.0, 3.0) - 0.5))
    cell = np.abs(fbm(p, 22.0, 11.0, 3) - 0.5)
    crack = (1.0 - smooth(0.0, 0.035, cell)) * crust
    plate = crust * (1.0 - crack)
    rock = np.array((0.045, 0.04, 0.038), np.float32) * (0.6 + 0.8 * fbm(p, 60.0, 5.0))[:, None]
    c["col"][:] = c["col"] * (1.0 - crust[:, None]) + rock * crust[:, None]
    c["col"] += np.array((0.5, 0.11, 0.01), np.float32) * (crack * 0.6)[:, None]
    c["height"] += 0.9 * plate * (0.7 + 0.6 * fbm(p, 40.0, 8.0)) - 0.3 * crack
    c["rough"][:] = c["rough"] * (1.0 - crust) + 0.88 * crust
    c["ao"] *= 1.0 - 0.45 * crack
    c["glow"] += crack * (0.35 + 0.65 * smooth(0.3, 0.7, fbm(p, 5.0, 17.0)))
    # the throat swollen with slag: its heat shows in the veins under the jaw
    nz = P["neck_01"].z
    throat = smooth(P["neck_01"].y - 0.01, P["neck_01"].y - 0.05, p[:, 1]) * smooth(nz - 0.05, nz, p[:, 2]) * smooth(nz + 0.05, nz + 0.02, p[:, 2])
    hot = (1.0 - smooth(0.0, 0.03, np.abs(fbm(p, 26.0, 41.0, 3) - 0.5))) * throat
    c["col"] += np.array((0.45, 0.1, 0.01), np.float32) * (hot * 0.5)[:, None]
    c["glow"] += 0.7 * hot
    burn = np.zeros(len(p), np.float32)                       # the forearms cooked at the pour
    for s in "lr":
        a, b = np.array(P["lowerarm_" + s]), np.array(P["hand_" + s])
        tt = ((p - a) @ (b - a)) / ((b - a) @ (b - a))
        t = np.clip(tt, 0.0, 1.0)
        # (the forearm only, fading out before the wrist: the cut was a ball round the wrist joint, a flat salmon patch
        # across the back of the hand that read in the engine as dark facets, 10 Dec)
        near = smooth(0.09, 0.07, np.linalg.norm(p - (a + t[:, None] * (b - a)), axis=1)) * (1.0 - smooth(0.7, 0.92, tt))
        burn = np.maximum(burn, near * smooth(0.5, 0.66, fbm(p, 16.0, 23.0)))
    char = (0.6 + 0.8 * fbm(p, 70.0, 29.0))[:, None]                # (blistered and crazed, not flat)
    c["col"][:] = c["col"] * (1.0 - 0.55 * burn[:, None]) + np.array((0.19, 0.06, 0.04), np.float32) * char * (0.55 * burn)[:, None]
    c["height"] += burn * (0.5 * fbm(p, 60.0, 31.0) - 0.25) - 0.12 * burn
    c["rough"] += 0.2 * (1.0 - crust) - 0.12 * burn                  # soot is matt; a burn is only a little slick


def _molten(o):
    """The ladle's slag, a flat lit disc on the old model: a cooling skin broken into rafts over the melt."""
    me = o.data
    co = np.array([v.co for v in me.vertices], np.float32)
    q = (co - co.mean(0)) @ np.linalg.svd(co - co.mean(0), full_matrices=False)[2][:2].T      # the disc's own plane
    q = q / np.abs(q).max() * 0.48 + 0.5
    uv = me.uv_layers.active or me.uv_layers.new()
    for lp in me.loops:
        uv.data[lp.index].uv = q[lp.vertex_index]
    n = 256
    g = (np.indices((n, n)).transpose(1, 2, 0)[..., ::-1] + 0.5) / n
    p3 = np.dstack([g, np.zeros((n, n))]).reshape(-1, 3).astype(np.float32)
    raft = (K.B.smooth(0.5, 0.58, K.B.fbm(p3, 5.0, 2.0)) * K.B.smooth(0.0, 0.02, np.abs(K.B.fbm(p3, 9.0, 6.0, 3) - 0.5))).reshape(n, n)
    hot = (1.0 - raft) * (1.0 - 0.45 * K.B.smooth(0.4, 1.0, np.linalg.norm(g - 0.5, axis=2) * 2.0))
    alb = np.array((0.05, 0.045, 0.04), np.float32) * raft[..., None] + np.array((0.5, 0.12, 0.02), np.float32) * (1.0 - raft)[..., None]
    orm = np.dstack([np.ones((n, n)), 0.35 + 0.5 * raft, np.zeros((n, n))]).astype(np.float32)
    emit = np.array((1.0, 0.34, 0.05), np.float32) * hot[..., None] + np.array((0.25, 0.3, 0.2), np.float32) * (hot ** 4)[..., None]
    K.B.material(o, "Molten", bpy.app.tempdir, alb, K.B.normal(K.B.blur(raft), 4.0), orm, emit, False, True)


def _seat_ladle(ladle, molten):
    """The ladle's butt cap stood 5 mm off the handle's end and its bowl 12 mm off the other (a cap floated over the handle
    in the close-up): both come to the handle, 4 and 8 mm over it."""
    bits = sorted(K.parts(ladle), key=lambda p: sum(ladle.data.vertices[i].co.y for i in p) / len(p))
    if len(bits) != 3:
        print("CINDER ladle: %d parts, not a cap, a handle and a bowl: not seated" % len(bits))
        return
    ys = [(min(ladle.data.vertices[i].co.y for i in p), max(ladle.data.vertices[i].co.y for i in p)) for p in bits]
    cap, bowl = bits[0], bits[-1]
    for part, dy in ((cap, ys[1][0] - ys[0][1] + 0.004), (bowl, ys[1][1] - ys[2][0] - 0.008)):
        for i in part:
            ladle.data.vertices[i].co.y += dy
        if part is bowl:
            for v in molten.data.vertices:
                v.co.y += dy
    print("CINDER ladle: %d parts, cap moved %.3f, bowl moved %.3f" % (len(bits), ys[1][0] - ys[0][1] + 0.004, ys[1][1] - ys[2][0] - 0.008))


def _lum(o):
    node = K.albedo(o)
    w, h = node.image.size
    hit = K.B.posmap(o, w)[1]
    a = np.empty(w * h * 4, np.float32)
    node.image.pixels.foreach_get(a)
    return float((a.reshape(h, w, 4)[hit][:, :3] @ K.B.LUM).mean())


def gear(arm, objs):
    by = K.named(objs)
    for n in ("G_Bib", "G_Straps", "G_Guards"):
        K.on_skin(by[n], by["G_Body"])
    K.over(by["G_Straps"], [by["G_Apron"], by["G_Breeches"]], 0.006, lambda co: co.z < 1.25)    # (the belt lay under the apron and its buckle came through it)
    K.over(by["G_Apron"], [by["G_Breeches"]], 0.006, lambda co: co.z > 0.4)                    # (the breeches' folds came through the apron's, a dark chevron at the thigh)
    _molten(by["G_Molten"])
    _seat_ladle(by["G_Ladle"], by["G_Molten"])
    K.tint(by["G_Bib"], (0.5, 0.4, 0.36), 0.8, 0.6, 1.0)
    # the straps' old atlas is near black: leather brown, as dark as the bib's mail is light
    lum = _lum(by["G_Straps"])
    print("CINDER straps were %.3f" % lum)
    K.tint(by["G_Straps"], tuple(np.array((0.26, 0.17, 0.11), np.float32) / max(lum, 0.02)), 0.8, 0.35, 2.0)
    K.tint(by["G_Guards"], (0.55, 0.45, 0.4), 0.8, 0.5, 3.0)
