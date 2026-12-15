"""The Risen Pilgrim (core/enemy/pilgrim.gd): a pilgrim who died on the road and got up out of its grave. Its build is
its old recipe's (aaa_chars/pilgrim.py: old, bowed, less starved than a Wretch); sallow as tallow, grey stubble on the jaw
(the skin is an old bearded man's), the monk's habit whole
with its cape, wide sleeves and rope girdle, the hem gone to rags on the road, the cowl raised; the wrists bound in linen
(painted into the skin); and from its old model the knotted staff on its own bone in the right fist (Prop_staff:
pilgrim.gd closes the fist round it and keeps it upright), the stub of candle at its breast and its flame; candle-gold
eyes."""
import json

from mathutils import Vector

from . import _hollowed as H
from . import _robed as R

LINEN = (0.48, 0.42, 0.31)
HABIT = (0.29, 0.265, 0.235)
SPEC = {
    "skin": "jartur69_old_slavic_male_with_genitals_and_beard", "flesh": (0.6, 0.54, 0.45), "bruise": (0.47, 0.4, 0.36), "glow": (1.0, 0.72, 0.32),
    "body": 0.28, "keep": ("foot_l", "foot_r", "ball_l", "ball_r"), "clear_margin": 0.022, "clear_rounds": 10, "clear_deaths": True, "claws": 0.02, "props": ("G_Staff", "G_Candle", "G_Eyes"), "clear": ("G_Robe",), "hood": (0.6, 0.7),
    "pieces": [("Hood", "donitz_monk_robe_hood", 0.34, HABIT, "head", None),
               ("Robe", "donitz_monk_robe", 0.4, HABIT, "skirt hide", ("foot_l", 0.13))],
}


def fit(name, o, P):
    if name == "Robe":
        R.one_sleeve(o)
        H.soften(o)


def skin(c):
    c["rough"] += 0.12                                               # tallow gone dry
    c["col"] *= (1.0 + 0.3 * c["smooth"](c["P"]["neck_01"].z, c["P"]["neck_01"].z + 0.08, c["p"][:, 2]))[:, None]      # (the cowl shades the face)
    for i, s in enumerate("lr"):
        H.bind(c, "lowerarm_" + s, "hand_" + s, 0.7, 1.0, LINEN, 21.0 + i)
        H.bind(c, "hand_" + s, "middle_01_" + s, 0.0, 0.8, LINEN, 25.0 + i, 0.06, 0.018)     # and on over the palm: the cuff hides the wrist


def gear(arm, objs):
    """The old model's flame was one mesh with its eyes: only the flame stays. The candle and it sit on the habit's
    breast at the height they had, and the skin the habit covers whole is not drawn."""
    import bmesh
    by = {o.name: o for o in objs}
    flame = next(o for o in objs if o.name.startswith("G_Eyes."))
    g = flame.vertex_groups["UpperChest"].index
    bm = bmesh.new()
    bm.from_mesh(flame.data)
    bm.verts.ensure_lookup_table()
    lit = {v.index for v in flame.data.vertices if any(x.group == g and x.weight > 0.5 for x in v.groups)}
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.index not in lit], context="VERTS")
    bm.to_mesh(flame.data)
    bm.free()
    for vg in [vg for vg in flame.vertex_groups if vg.name not in arm.data.bones]:
        flame.vertex_groups.remove(vg)
    flame.name = flame.data.name = "G_Flame"
    candle = by["G_Candle"]
    up = Vector(json.loads(candle["heads"])["UpperChest"]).z - arm.data.bones["UpperChest"].head_local.z
    zc = sum(v.co.z for v in candle.data.vertices) / len(candle.data.vertices) + up
    front = min(v.co.y for o in (by["G_Robe"], by["G_Hood"]) for v in o.data.vertices if abs(v.co.x) < 0.05 and abs(v.co.z - zc) < 0.04)
    move = Vector((0.0, front + 0.02 - max(v.co.y for v in candle.data.vertices), up))
    for o in (candle, flame):
        for v in o.data.vertices:
            v.co += move
    bones, robe = arm.data.bones, by["G_Robe"]
    neck, arms = bones["Neck"].head_local.z - 0.07, []
    for s in ("Left", "Right"):                                      # (the forearm stays from a thumb's length inside the cuff)
        a, d = bones[s + "LowerArm"].head_local, bones[s + "Hand"].head_local - bones[s + "LowerArm"].head_local
        cuff = max(t for t, off in (((v.co - a).dot(d) / d.length_squared, (v.co - a).cross(d).length / d.length)
                                    for v in robe.data.vertices) if off < 0.12 and t < 1.5)
        arms.append((a, d, cuff - 0.12))

    def shown(p):
        return any(abs(p.x) > 0.25 and (p.x > 0.0) == (a.x > 0.0) and (p - a).dot(d) / d.length_squared > t for a, d, t in arms)
    H.unseen(by["G_Body"], ("Hips", "Spine", "Chest", "UpperChest", "LeftUpperLeg", "RightUpperLeg") + tuple(
        s + b for s in ("Left", "Right") for b in ("Shoulder", "UpperArm", "LowerArm")), lambda p: 0.5 < p.z < neck and not shown(p))
    # and the forearm's long faces that ran from under the sleeve to the wrist: the sleeve lies on the arm, they came through it
    H.unseen(by["G_Body"], ("LeftLowerArm", "RightLowerArm"), lambda p: not shown(p), False)
    # and the shoulders' long faces that reached the neck: one showed between the cowl and the cape at a stride (the throat stays)
    H.unseen(by["G_Body"], ("UpperChest", "LeftShoulder", "RightShoulder"),
             lambda p: neck - 0.15 < p.z < neck and (abs(p.x) > 0.06 or p.y > 0.0), False)
