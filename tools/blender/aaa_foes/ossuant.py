"""The Ossuant (core/enemy/ossuant.gd): the Ossuary's dead, a dried husk wearing its own bones as armour. Its build is
its old recipe's (aaa_chars/ossuant.py); skin gone to dust-brown leather, the face drawn back to a skull (the sockets
and the nose cavity dark, the lips gone from the teeth), the spine standing out of the back, a rag at the hips, long
bone claws, gold eyes; and from its old model the cage of ribs, the bone plates, the crest, the sinew bindings and the
skull trophy on the left shoulder."""
import numpy as np

from aaa_foes import _carried as K

SPEC = {
    "skin": "old_caucasian_male", "flesh": (0.4, 0.335, 0.26), "bruise": (0.22, 0.14, 0.09), "glow": (1.0, 0.8, 0.45),
    "body": 0.42, "claws": 0.036, "prop_ref": "Hips", "props": ("G_Ribs", "G_Plates", "G_Skull", "G_Crest", "G_Sinew"),
    "pieces": [("Rag", "toigo_long_full_skirt", 0.5, (0.24, 0.2, 0.15), "skirt hide", ("calf_l", 0.2))],
}
IVORY = np.array((0.5, 0.44, 0.33), np.float32)


def skin(c):
    """The skull under the face, and the spine's knobs down the back."""
    p, P, smooth = c["p"], c["P"], c["smooth"]
    eye = np.array(P["lid_l"])
    mouth = np.array(P["jaw"])
    face = (p[:, 2] > P["neck_01"].z) & (p[:, 1] < P["head"].y + 0.01)
    c["col"] *= (1.0 + 0.45 * smooth(P["neck_01"].z, P["neck_01"].z + 0.06, p[:, 2]))[:, None]      # (the photo's stubble: a dark head)
    dark = np.zeros(len(p), np.float32)
    for s in (1.0, -1.0):                                   # the sockets: wide, drooping outward
        d = (p - eye * np.array((s, 1.0, 1.0), np.float32)) * np.array((1.0, 0.35, 1.25), np.float32)
        dark = np.maximum(dark, smooth(0.031, 0.019, np.linalg.norm(d, axis=1)))
    nz = eye[2] - 0.043                                     # the nose cavity: a spade, split by the septum
    t = (p[:, 2] - (nz - 0.02)) / 0.04
    nose = ((t > 0.0) & (t < 1.0)) * smooth(0.002, 0.0, np.abs(p[:, 0]) - 0.016 * (1.0 - np.clip(t, 0.0, 1.0)) ** 0.6) \
        * smooth(0.0012, 0.003, np.abs(p[:, 0]))
    dark = np.maximum(dark, nose) * face
    c["col"] *= (1.0 - 0.93 * dark)[:, None]
    c["height"] -= 0.6 * dark
    c["ao"] *= 1.0 - 0.7 * dark
    c["rough"] += 0.2 * dark
    # the teeth where the lips were (the first ones were painted 2 cm over the mouth, on the upper lip): two rows at the
    # mouth's own height, each tooth its own width, height and shape (a wide central incisor, a narrow lateral, a long pointed
    # canine, blunt premolars and molars, one in seven chipped to a stub), bone-coloured and matt (9 Dec: identical rectangles
    # with a low roughness read as glass tiles), stained toward the root, a red-brown gum, black where two teeth part
    mz = eye[2] - 0.079                                             # (where G_Teeth's own middle is on this body)
    dz = p[:, 2] - mz - 0.2 * p[:, 0] ** 2 / 0.03                 # (the rows rise to the corners of the jaw)
    top = dz > 0.0
    ax, adz = np.abs(p[:, 0]), np.abs(dz)
    inside = smooth(0.034, 0.029, ax) * face * (p[:, 1] < mouth[1] - 0.02)
    wid = np.array((0.0090, 0.0070, 0.0078, 0.0068, 0.0086, 0.0094), np.float32)       # from the midline out
    edges = np.concatenate(([0.0], np.cumsum(wid))).astype(np.float32)
    axs = ax / np.where(top, 1.0, 0.82)                             # (the lower row's teeth are narrower)
    j = np.clip(np.searchsorted(edges, axs, side="right") - 1, 0, len(wid) - 1)
    fx = (axs - edges[j]) / wid[j] - 0.5                            # across the tooth, -0.5..0.5

    def rnd(k, s):
        r = np.sin((k + s) * 12.9898 + s * 78.233) * 43758.5453
        return r - np.floor(r)
    key = j + 7.0 * (p[:, 0] < 0.0) + 17.0 * top
    r1, r2, r3 = rnd(key, 1.0), rnd(key, 2.0), rnd(key, 3.0)        # one a tooth, the same down its length
    reach = np.array((0.0110, 0.0094, 0.0128, 0.0088, 0.0078, 0.0072), np.float32)[j] * (0.78 + 0.44 * r1) * np.where(r3 > 0.86, 0.5, 1.0)
    u = adz / reach                                                 # 0 at the bite, 1 at the root
    hw = np.where(j == 2, 0.43 * (0.2 + 0.8 * smooth(0.0, 1.0, u)), 0.48 * (0.9 + 0.1 * u)) * (0.88 + 0.12 * r2)      # a canine tapers to its tip
    cx = np.abs(fx - 0.08 * (r2 - 0.5))
    tooth = smooth(hw, hw - 0.3, cx) * smooth(1.0, 0.82, u.clip(0.0, 3.0)) * smooth(0.0006, 0.0015, adz) * inside
    tooth *= 1.0 - (r3 > 0.86) * (c["noise3"](p, 260.0, 8.0) > 0.62) * (u < 0.55)      # (a chipped one's ragged edge)
    gum = inside * smooth(0.0175, 0.0135, adz)                       # the red-brown the teeth stand in
    tooth = np.minimum(tooth, gum)
    stain = c["noise3"](p, 220.0, 3.0)
    root = smooth(0.3, 1.0, u.clip(0.0, 1.0))
    crack = (np.abs(fx - 0.3 * (r2 - 0.5)) < 0.035) * (r1 > 0.55) * smooth(0.1, 0.45, u)
    ivory = IVORY * (0.82 + 0.3 * stain)[:, None] * (0.72 + 0.4 * (1.0 - (2.0 * fx) ** 2).clip(0.0))[:, None]      # (a crown: lit at the middle, round at the sides)
    tc = (ivory * (1.0 - 0.55 * root)[:, None] + np.array((0.34, 0.23, 0.12), np.float32) * (0.3 * root)[:, None]) * (1.0 - 0.3 * crack)[:, None]
    red = smooth(0.75, 1.15, u.clip(0.0, 3.0))                       # root and gum: red-brown; between two teeth at the bite: black
    gap = np.array((0.1, 0.08, 0.06), np.float32) * (1.0 - red)[:, None] \
        + np.array((0.13, 0.05, 0.045), np.float32) * (red * (0.6 + 0.8 * c["noise3"](p, 150.0, 5.0)))[:, None]
    c["col"][:] = c["col"] * (1.0 - gum[:, None]) + tc * tooth[:, None] + gap * (gum - tooth).clip(0.0)[:, None]
    c["height"] += 0.2 * tooth * (1.0 - 4.0 * fx ** 2).clip(0.2) - 0.3 * (gum - tooth).clip(0.0) - 0.2 * tooth * crack
    c["rough"][:] = c["rough"] * (1.0 - gum) + 0.62 * tooth + 0.8 * (gum - tooth).clip(0.0)
    c["ao"] *= 1.0 - 0.35 * (gum - tooth).clip(0.0)
    hollow = np.zeros(len(p), np.float32)                   # under the cheekbones and at the temples
    for s in (1.0, -1.0):
        for off, r in (((0.045, 0.0, -0.055), 0.03), ((0.062, 0.03, 0.012), 0.026)):
            hollow = np.maximum(hollow, np.exp(-(np.linalg.norm(p - (eye + np.array(off, np.float32)) * np.array((s, 1.0, 1.0), np.float32), axis=1) / r) ** 2))
    hollow *= face
    c["col"] *= (1.0 - 0.5 * hollow)[:, None]
    c["ao"] *= 1.0 - 0.4 * hollow
    # the spine: a knob every 33 mm from the nape to the hips
    back = smooth(P["spine_02"].y + 0.02, P["spine_02"].y + 0.07, p[:, 1])
    zz = (P["neck_01"].z - p[:, 2]) / 0.033
    knob = np.exp(-(p[:, 0] / 0.011) ** 2) * np.exp(-(((zz % 1.0) - 0.5) / 0.3) ** 2) * back * (p[:, 2] > P["pelvis"].z) * (p[:, 2] < P["neck_01"].z)
    c["height"] += 0.5 * knob
    c["col"] *= (1.0 + 0.35 * knob)[:, None]
    c["rough"] += 0.12                                      # dried: no sheen anywhere


def _taper_pegs(o):
    """The shoulder ornament's peg was a plain cylinder with a flat-cut top (F-17): each loose part three times longer than it is
    wide is drawn in toward its upper end (to a third of its width), the cut top a stub of a point."""
    me = o.data
    for part in K.parts(o):
        co = [me.vertices[i].co for i in part]
        lo = [min(c[k] for c in co) for k in range(3)]
        size = [max(c[k] for c in co) - lo[k] for k in range(3)]
        a = max(range(3), key=lambda k: size[k])
        others = [k for k in range(3) if k != a]
        print("OSSUANT skull part: %d vertices, size %s" % (len(part), [round(x, 3) for x in size]))
        if size[a] < 3.0 * max(size[k] for k in others) or len(part) < 8:
            continue
        top = 1.0 if sum(c[a] for c in co) / len(co) > 0 or a != 2 else 1.0     # (the longest axis's high end is the free end: the peg stands up)
        mid = [lo[k] + 0.5 * size[k] for k in others]
        for i in part:
            v = me.vertices[i]
            t = (v.co[a] - lo[a]) / size[a]
            f = 1.0 - 0.67 * max(0.0, (t - 0.25) / 0.75)
            for k, m in zip(others, mid):
                v.co[k] = m + (v.co[k] - m) * f


def gear(arm, objs):
    by = K.named(objs)
    for n, rigid in (("G_Ribs", False), ("G_Sinew", False), ("G_Plates", True), ("G_Crest", True)):
        K.on_skin(by[n], by["G_Body"], rigid)
    _taper_pegs(by["G_Skull"])
    K.B.material(by["G_Claws"], "Claws", K.bpy.app.tempdir, K.B.flat((0.42, 0.36, 0.26)), K.B.flat((0.5, 0.5, 1.0)), K.B.flat((1.0, 0.4, 0.0)))
