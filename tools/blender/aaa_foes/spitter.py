"""The Spitter (core/enemy/spitter.gd): a bloated acid-fisher of the hollowed. Its build is its old recipe's
(aaa_chars/spitter.py: the bile belly, the jowled throat, the wide flat toad's head); grey-green skin gone wet, warts
across the back and a bank of lit glands between the shoulder blades, a ragged loincloth, and from its old model the
leather harness and belt, the phials of bile, the wraps, and the iron cradle round the throat that holds the sac
(spitter.gd hangs it on the Prop_sac bone)."""
import numpy as np

from aaa_foes import _carried as K

SPEC = {
    "skin": "middleage_caucasian_male", "flesh": (0.3, 0.37, 0.27), "bruise": (0.17, 0.3, 0.23), "glow": (0.4, 1.0, 0.6),
    "body": 0.45, "claws": 0.022, "props": ("G_Cradle", "G_Harness", "G_Phials", "G_Bile", "G_Wraps"), "prop_ref": "Hips",
    "pieces": [("Loin", "toigo_long_full_skirt", 0.6, (0.21, 0.2, 0.14), "skirt hide", ("calf_l", 0.2))],
}


def _spots(n, seed, x, z):
    rng = np.random.default_rng(seed)
    return np.column_stack([rng.uniform(*x, n), rng.uniform(*z, n), rng.uniform(0.0, 1.0, n)])


def skin(c):
    """Warts over the back, shoulders and scalp; the gland bank between the shoulder blades, each gland a swollen
    blister lit from inside; the throat pouch and belly paler and wet."""
    p, P, smooth = c["p"], c["P"], c["smooth"]
    back = smooth(P["spine_02"].y - 0.02, P["spine_02"].y + 0.04, p[:, 1])
    z0, z1 = P["spine_01"].z, P["head"].z + 0.2
    on = np.nonzero(back > 0.0)[0]                      # (the back's texels only: a quarter of the picture)
    q = p[on]
    wart = np.zeros(len(p), np.float32)
    for x, z, s in _spots(150, 31, (-0.24, 0.24), (z0, z1)):
        r = 0.005 + 0.009 * s
        d2 = (q[:, 0] - x) ** 2 + (q[:, 2] - z) ** 2
        wart[on] = np.maximum(wart[on], np.exp(-d2 / (r * r)))
    wart *= back
    c["height"] += 0.4 * wart
    rim = wart * (1.0 - wart) * 4.0                                              # dark round each, a sallow head on it
    c["col"] *= (1.0 - 0.35 * rim)[:, None]
    c["col"] += np.array((0.1, 0.09, 0.02), np.float32) * smooth(0.5, 0.95, wart)[:, None]
    c["ao"] *= 1.0 - 0.3 * rim
    # the glands: eleven between the shoulder blades and down the back, as the old model set them
    rng = np.random.default_rng(5)
    zc = (P["spine_03"].z + P["neck_01"].z) * 0.5 - 0.02
    core = np.zeros(len(p), np.float32)
    swell = np.zeros(len(p), np.float32)
    for k in range(11):
        x = -0.12 + 0.024 * k + rng.uniform(-0.01, 0.01)
        z = zc + 0.04 * np.sin(k * 1.7) - (0.09 if k % 3 == 2 else 0.0)
        r = 0.017 + 0.009 * rng.random()
        d2 = (q[:, 0] - x) ** 2 + ((q[:, 2] - z) / 1.15) ** 2
        swell[on] = np.maximum(swell[on], np.exp(-d2 / (1.9 * r * r)))
        core[on] = np.maximum(core[on], smooth(r, r * 0.35, np.sqrt(d2)))
    core *= back
    swell *= back
    c["height"] += 0.8 * swell
    c["col"] *= (1.0 - 0.45 * (swell - core).clip(0.0))[:, None]                 # a dark stretched rim round each
    c["col"][:] = c["col"] * (1.0 - core[:, None]) + np.array((0.1, 0.42, 0.3), np.float32) * core[:, None]
    c["glow"] += core * (0.55 + 0.45 * c["noise3"](p, 120.0, 7.0))
    c["rough"] -= 0.4 * core
    c["ao"] *= 1.0 - 0.4 * (swell - core).clip(0.0)
    # the belly and the throat pouch: stretched pale and slick
    front = smooth(P["spine_02"].y, P["spine_02"].y - 0.08, p[:, 1])
    pale = front * np.maximum(np.exp(-((p[:, 2] - P["spine_01"].z) / 0.13) ** 2),
                              np.exp(-((p[:, 2] - P["neck_01"].z) / 0.06) ** 2) * (np.abs(p[:, 0]) < 0.1))
    c["col"] *= (1.0 + 0.3 * pale)[:, None]
    c["col"][:, 0] += 0.035 * pale
    c["rough"] -= 0.1 * pale
    c["col"] *= (1.0 + 0.5 * smooth(P["neck_01"].z, P["neck_01"].z + 0.06, p[:, 2]))[:, None]      # (the photo's stubble: a dark head)


def _seat_cradle(arm, cradle, body, sink=0.02):
    """The throat ring floated: 2-3 cm over the shoulders at the back and 8 cm in front of the chest, the sac's cage hanging
    from it clear of the body. The ring (the cradle's largest loose part) is brought down onto the neck's base and shoulders,
    as the harness's straps lie on the back (K.hug), and the prongs and the bar under the sac, with the sac's bone, go with the
    way its front has come, and `sink` more toward the chest: the sac sits in the throat, not hung in front of it."""
    import bpy
    from mathutils import Vector
    ring = max(K.parts(cradle), key=len)
    vs = cradle.data.vertices
    cy = sum(vs[i].co.y for i in ring) / len(ring)
    front = [i for i in ring if vs[i].co.y < cy - 0.1 and abs(vs[i].co.x) < 0.06]
    was = {i: vs[i].co.copy() for i in front}
    K.hug(cradle, body, 0.004, 0.14, only=ring)
    move = sum((vs[i].co - was[i] for i in front), Vector()) / len(front) + Vector((0.0, sink, 0.0))
    rest = set(range(len(vs))) - set(ring)
    for i in rest:
        vs[i].co += move
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    b = arm.data.edit_bones["Prop_sac"]
    b.head, b.tail = b.head + move, b.tail + move
    bpy.ops.object.mode_set(mode="OBJECT")
    return move


def gear(arm, objs):
    by = K.named(objs)
    body, harness, loin = by["G_Body"], by["G_Harness"], by["G_Loin"]
    belt = [v.index for v in harness.data.vertices if v.co.z < 0.92]            # the belt and the strap ends on it
    was = {i: harness.data.vertices[i].co.copy() for i in belt}
    K.hug(harness, body)
    K.over(harness, [loin], 0.006, lambda co: co.z < 1.03)                      # the belt and the straps' ends over the skirt
    from mathutils.kdtree import KDTree
    kd = KDTree(len(belt))
    for k, i in enumerate(belt):
        kd.insert(was[i], k)
    kd.balance()
    for n in ("G_Phials", "G_Bile"):                                            # what hangs from the belt moves with it
        for v in by[n].data.vertices:
            _c, k, _d = kd.find(v.co)
            v.co += harness.data.vertices[belt[k]].co - was[belt[k]]
    print("SPITTER cradle moved by (%.3f, %.3f, %.3f) m" % tuple(_seat_cradle(arm, by["G_Cradle"], body)))
    for n in ("G_Harness", "G_Wraps"):
        K.on_skin(by[n], body)
    K.tint(by["G_Harness"], (0.5, 0.44, 0.42), 0.7)
    K.tint(by["G_Wraps"], (0.7, 0.66, 0.6))
