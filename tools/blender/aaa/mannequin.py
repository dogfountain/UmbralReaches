"""A plain mannequin skinned to UmbralHumanoid: the test body for the shared animation library (tools/blender/aaa/anim_lib.py)
until a real character lands. Tapered tubes per bone, weighted by distance to the bones, so every joint bends as flesh.

    from aaa import mannequin
    body = mannequin.build(arm)          # a mesh object parented to `arm` (an UmbralHumanoid), armature-modified

Run alone it writes art/models/aaa/mannequin.glb (default proportions) and mannequin_wretch.glb (the shambler's: shorter,
long arms) with the rest pose only, for the retarget tests in Godot:
    blender -b --python tools/blender/aaa/mannequin.py
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from aaa import skeleton  # noqa: E402

ROOT = skeleton.ROOT

# bone -> (radius at head, radius at tail, width factor across the body (X), depth factor (Y)), metres at 1.8 m
TUBES = {
    "Hips": (0.15, 0.15, 1.25, 0.85), "Spine": (0.15, 0.155, 1.2, 0.8), "Chest": (0.16, 0.175, 1.25, 0.8),
    "UpperChest": (0.175, 0.15, 1.3, 0.8), "Neck": (0.05, 0.048, 1.0, 1.0), "Head": (0.085, 0.095, 0.9, 1.1),
    "UpperArm": (0.052, 0.042, 1.0, 1.0), "LowerArm": (0.042, 0.032, 1.0, 1.0), "Hand": (0.03, 0.026, 1.5, 0.5),
    "UpperLeg": (0.092, 0.062, 1.0, 1.0), "LowerLeg": (0.06, 0.04, 1.0, 1.0), "Foot": (0.042, 0.034, 1.0, 1.2),
    "Toes": (0.034, 0.02, 1.2, 0.7), "Shoulder": (0.05, 0.05, 1.0, 1.0),
}


def _base(name):
    for s in ("Left", "Right"):
        if name.startswith(s):
            return name[len(s):]
    return name


def _tube(bm, head, tail, r0, r1, wx, wy, rest_roll_up=Vector((0, 0, 1)), sides=10, rings=5):
    """A capped, tapered tube from head to tail; (wx, wy) stretch its section across the body (X) and front to back (Y)."""
    axis = tail - head
    ln = axis.length
    z = axis.normalized()
    ref = Vector((0, 1, 0)) if abs(z.dot(Vector((0, 1, 0)))) < 0.9 else Vector((1, 0, 0))
    x = ref.cross(z).normalized()
    y = z.cross(x).normalized()
    # section stretched along world X / Y, not the bone's own axes: project
    verts = []
    for ri in range(rings):
        t = ri / (rings - 1)
        r = r0 + (r1 - r0) * t
        # bulge a little mid-bone: muscle, not a pipe
        r *= 1.0 + 0.10 * math.sin(math.pi * t)
        ring = []
        for si in range(sides):
            a = 2 * math.pi * si / sides
            d = x * math.cos(a) + y * math.sin(a)
            d = Vector((d.x * wx, d.y * wy, d.z))
            ring.append(bm.verts.new(head + z * (ln * t) + d * r))
        verts.append(ring)
    for ri in range(rings - 1):
        for si in range(sides):
            a, b = verts[ri][si], verts[ri][(si + 1) % sides]
            c, d = verts[ri + 1][(si + 1) % sides], verts[ri + 1][si]
            bm.faces.new((a, b, c, d))
    for ring, tip, flip in ((verts[0], head - z * r0 * 0.5, True), (verts[-1], tail + z * r1 * 0.5, False)):
        cap = bm.verts.new(tip)
        for si in range(sides):
            a, b = ring[si], ring[(si + 1) % sides]
            bm.faces.new((cap, b, a) if flip else (cap, a, b))


def build(arm, name="Mannequin", tint=(0.55, 0.52, 0.5, 1.0)):
    """The mannequin mesh for armature object `arm`, skinned and armature-modified."""
    bm = bmesh.new()
    seg = {}
    for b in arm.data.bones:
        if _base(b.name) in TUBES:
            r0, r1, wx, wy = TUBES[_base(b.name)]
            _tube(bm, b.head_local, b.tail_local, r0, r1, wx, wy)
            seg[b.name] = (b.head_local.copy(), b.tail_local.copy())
    # a nose so the front reads (the character faces -Y)
    hd = arm.data.bones["Head"]
    nose = hd.head_local + (hd.tail_local - hd.head_local) * 0.5 + Vector((0, -0.095, 0))
    _tube(bm, nose + Vector((0, 0.03, 0)), nose + Vector((0, -0.04, 0)), 0.018, 0.004, 1, 1, sides=6, rings=2)
    # a cheek-to-cheek visor line so the head's yaw reads
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mat = bpy.data.materials.new("mannequin")
    mat.diffuse_color = tint
    mesh.materials.append(mat)
    # weights: nearest bone segments, inverse distance
    deform = [b for b in arm.data.bones if b.use_deform and b.name in seg or b.name.startswith(("LeftThumb", "RightThumb"))]
    segs = {}
    for b in arm.data.bones:
        if not b.use_deform:
            continue
        segs[b.name] = (b.head_local.copy(), b.tail_local.copy())
    # fingers carry no tube: their weight goes to the hand through the nearest-segment rule anyway
    groups = {n: obj.vertex_groups.new(name=n) for n in segs}
    for v in mesh.vertices:
        p = v.co
        ds = []
        for n, (h, t) in segs.items():
            d = t - h
            L2 = max(d.length_squared, 1e-9)
            u = max(0.0, min(1.0, (p - h).dot(d) / L2))
            ds.append((((h + d * u) - p).length, n))
        ds.sort()
        top = ds[:3]
        ws = [1.0 / (max(dd - top[0][0] * 0.0, 0.004) ** 3) for dd, _ in top]
        # bones far from the nearest do not take part
        tot = 0.0
        pick = []
        for (dd, n), w in zip(top, ws):
            if dd <= top[0][0] + 0.07:
                pick.append((n, w))
                tot += w
        for n, w in pick:
            groups[n].add([v.index], w / tot, "REPLACE")
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    obj.parent = arm
    for p in mesh.polygons:
        p.use_smooth = True
    return obj


def export(path, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_yup=True,
                              export_animations=False, export_apply=False)


if __name__ == "__main__":
    os.makedirs(os.path.join(ROOT, "art", "models", "aaa"), exist_ok=True)
    for tag, props in (("mannequin", {}),
                       ("mannequin_wretch", {"height": 1.7, "arm_len": 1.18, "leg_len": 0.93, "shoulder_w": 0.92, "head": 0.95,
                                              "hip_w": 0.9, "torso_len": 0.95})):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        arm = skeleton.build(name="UmbralHumanoid", proportions=props)
        body = build(arm, name=tag)
        export(os.path.join(ROOT, "art", "models", "aaa", tag + ".glb"), [arm, body])
        print("MANNEQUIN %s %d verts" % (tag, len(body.data.vertices)))
