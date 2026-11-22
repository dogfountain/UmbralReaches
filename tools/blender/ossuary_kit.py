"""THE OSSUARY'S MODULAR MASONRY KIT: small modelled pieces the deep halls (core/world/realm/wonders/r39/dungeon_kit.gd) lay along their own
layout instead of plain kit boxes, so one kit serves every hall. The pieces carry vertex colour only (the game draws them with the kit's own
Order's ashlar material, OssKit.mat("stone_big"), so they keep the oss_ashlar look); the joints are modelled (a recessed core, dressed stones
proud of it, each its own depth), so the courses read at 3 m.

  tools/blender/run.sh ossuary_kit.py -- [--preview DIR]

  art/models/ossuary_kit.glb
      WallBayA, WallBayB   2.0 (along the wall) x 1.0 (up) x 0.8 (thick), both faces coursed (two 0.5 m courses, stones 0.5-1.1 m, bond differs)
      FloorFlag            2.0 x 0.12 x 2.0, four worn flags with their joints sunk; its top at +0.06 (the game sets it flush with the floor)
Frame of every piece: centred on its own origin; +x along the wall / the flag's east edge, +y up, +z across the thickness. Godot's own axes
(the file is exported y-up, so x, y, z map straight across).
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
from mathutils import Vector, Matrix
import polish_lib as PL
import r37_west as W

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = args[args.index("--preview") + 1] if "--preview" in args else ""


def g(x, y, z):
    """Godot (x, y, z) -> Blender (x, -z, y)."""
    return Vector((x, -z, y))


def box(P, name, c, size, tone, rnd):
    bm = P.of(name)
    lay = bm.verts.layers.float_color.get("vc") or bm.verts.layers.float_color.new("vc")
    M = Matrix.Translation(g(*c)) @ Matrix.Diagonal((size[0], size[2], size[1], 1.0))
    r = bmesh.ops.create_cube(bm, size=1.0, matrix=M)
    for v in r["verts"]:
        v[lay] = (tone, tone * 0.98, tone * 0.94, 1.0)


def wall_bay(variant):
    P = PL.CP()
    rnd = random.Random(40 + variant)
    name = "WallBay%s" % "AB"[variant]
    bm = P.of("hewn")
    box(P, "hewn", (0, 0, 0), (2.0, 1.0, 0.72), 0.5, rnd)                  # the mortared core (dark)
    courses = ([0.9, 1.1], [1.0, 0.5, 0.5]) if variant == 0 else ([1.2, 0.8], [0.6, 1.4])
    for face in (-1.0, 1.0):
        for ci, lens in enumerate(courses if face > 0 else courses[::-1]):
            x = -1.0
            y = -0.25 if ci == 0 else 0.25
            for ln in lens:
                pr = rnd.uniform(0.03, 0.09)
                box(P, "hewn", (x + ln * 0.5, y, face * (0.36 + pr * 0.5)), (ln - 0.035, 0.47, pr), rnd.uniform(0.82, 1.0), rnd)
                x += ln
    return PL.finish(P, name, uv_tile={"hewn": 1.9})


def root_bay(variant):
    """A root-walled bay (the witch's cellar): an earth core with gnarled roots running across both faces, thick roots crossing thin ones."""
    P = PL.CP()
    rnd = random.Random(90 + variant)
    name = "RootBay%s" % "AB"[variant]
    bm = P.of("hewn")
    lay = bm.verts.layers.float_color.get("vc") or bm.verts.layers.float_color.new("vc")
    box(P, "hewn", (0, 0, 0), (2.0, 1.0, 0.74), 0.28, rnd)                    # the packed earth, dark
    for face in (-1.0, 1.0):
        for q in range(4):
            y0 = -0.38 + q * 0.26 + rnd.uniform(-0.05, 0.05)
            z0 = face * (0.37 + rnd.uniform(0.0, 0.05))
            amp = rnd.uniform(0.05, 0.14)
            ph = rnd.uniform(0, 6.28)
            r0 = rnd.uniform(0.05, 0.1)
            ring = []
            for st in range(5):
                x = -1.0 + 2.0 * st / 4.0
                cy = y0 + amp * math.sin(ph + st * 1.3)
                cz = z0 + face * rnd.uniform(0.0, 0.025)
                r = r0 * (1.0 - 0.25 * abs(st - 2) / 2.0)
                ring.append([bm.verts.new(g(x, cy + math.cos(a) * r, cz + math.sin(a) * r * 1.2)) for a in (0.0, math.pi * 0.5, math.pi, math.pi * 1.5)])
            for st in range(4):
                for k in range(4):
                    f = bm.faces.new([ring[st][k], ring[st][(k + 1) % 4], ring[st + 1][(k + 1) % 4], ring[st + 1][k]])
                    for v in f.verts:
                        v[lay] = (0.5, 0.37, 0.25, 1.0)
    return PL.finish(P, name, uv_tile={"hewn": 1.9})


def pier_shaft():
    """A column's shaft, 1 m of it: two octagonal drums with a sunk joint between (radius 0.5, the game scales it to the column's radius and height)."""
    P = PL.CP()
    bm = P.of("hewn")
    lay = bm.verts.layers.float_color.get("vc") or bm.verts.layers.float_color.new("vc")
    for (zc, hgt, rad, tone) in ((-0.25, 0.48, 0.5, 0.9), (0.25, 0.48, 0.5, 0.84), (0.0, 0.06, 0.45, 0.4)):
        r = bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=rad, radius2=rad, depth=hgt, matrix=Matrix.Translation((0, 0, zc)) @ Matrix.Rotation(math.pi / 8, 4, 'Z'))
        for v in r["verts"]:
            v[lay] = (tone, tone * 0.98, tone * 0.94, 1.0)
    return PL.finish(P, "PierShaft", uv_tile={"hewn": 1.9})


def ceil_bay():
    """A ceiling bay, 2 x 2 m, its underside at the origin facing down: a thin slab, two ribs across it and a boss where they cross."""
    P = PL.CP()
    rnd = random.Random(55)
    box(P, "hewn", (0, 0.05, 0), (2.0, 0.1, 2.0), 0.55, rnd)
    box(P, "hewn", (0, -0.07, 0), (2.0, 0.14, 0.22), 0.8, rnd)
    box(P, "hewn", (0, -0.07, 0), (0.22, 0.14, 2.0), 0.8, rnd)
    box(P, "hewn", (0, -0.12, 0), (0.42, 0.1, 0.42), 0.9, rnd)
    return PL.finish(P, "CeilBay", uv_tile={"hewn": 1.9})


def drum_bay():
    """One of the Count drum's 36 wall segments (oss_deep.gd _drum: radius 3.4 outside, 2.95 in, 3.4 m high): 0.6 wide, 0.45 thick, four courses of
    dressed stones proud on both faces. +x along the wall, +y up, +z outward; the game bends it round the drum by placing 36 of them."""
    P = PL.CP()
    rnd = random.Random(31)
    box(P, "hewn", (0, 0, 0), (0.6, 3.4, 0.39), 0.45, rnd)
    for face in (-1.0, 1.0):
        for c in range(4):
            ch = 3.4 / 4.0
            pr = rnd.uniform(0.03, 0.06)
            off = rnd.uniform(-0.02, 0.02) if c % 2 else 0.0
            box(P, "hewn", (off, -1.7 + ch * (c + 0.5), face * (0.195 + pr * 0.5)), (0.58, ch - 0.04, pr), rnd.uniform(0.8, 1.0), rnd)
    return PL.finish(P, "DrumBay", uv_tile={"hewn": 1.9})


def parapet_bay():
    """A parapet bay, 1 m long, 1 m high, 0.3 thick: a core, two courses of stones on each face, a coping slab. The game scales it to the run."""
    P = PL.CP()
    rnd = random.Random(61)
    box(P, "hewn", (0, -0.05, 0), (1.0, 0.9, 0.24), 0.45, rnd)
    for face in (-1.0, 1.0):
        for c in range(2):
            pr = rnd.uniform(0.02, 0.04)
            box(P, "hewn", (0, -0.45 + 0.45 * (c + 0.5), face * (0.12 + pr * 0.5)), (0.98, 0.43, pr), rnd.uniform(0.82, 1.0), rnd)
    box(P, "hewn", (0, 0.45, 0), (1.0, 0.1, 0.32), 0.92, rnd)
    return PL.finish(P, "ParapetBay", uv_tile={"hewn": 1.9})


def floor_flag():
    P = PL.CP()
    rnd = random.Random(77)
    box(P, "hewn", (0, -0.03, 0), (2.0, 0.06, 2.0), 0.35, rnd)               # the bed, dark
    for ix in (-1, 1):
        for iz in (-1, 1):
            wear = rnd.uniform(-0.012, 0.0)
            box(P, "hewn", (ix * 0.5, 0.03 + wear * 0.5, iz * 0.5), (0.97, 0.06 + wear, 0.97), rnd.uniform(0.74, 0.98), rnd)
    return PL.finish(P, "FloorFlag", uv_tile={"hewn": 1.9})


def build():
    W.reset()
    objs = wall_bay(0) + wall_bay(1) + root_bay(0) + root_bay(1) + floor_flag() + pier_shaft() + ceil_bay() + drum_bay() + parapet_bay()
    for o in objs:
        o.name = o.name.split("__")[0]
        o.data.name = o.name
    print("OSSKIT", {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs})
    W.export(objs, os.path.join(W.MODELS, "ossuary_kit.glb"), "ossuary_kit")
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        preview(objs)


def preview(objs):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 24
    sc.cycles.use_denoising = True
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.01, 0.01, 0.015, 1)
    tex = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "models")
    m = bpy.data.materials.new("pv")
    m.use_nodes = True
    nt = m.node_tree
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(os.path.join(tex, "oss_abbey_Oss_Ashlar_albedo.png"))
    mul = nt.nodes.new("ShaderNodeMixRGB")
    mul.blend_type = 'MULTIPLY'
    mul.inputs[0].default_value = 1.0
    nt.links.new(img.outputs[0], mul.inputs[1])
    nt.links.new(vc.outputs[0], mul.inputs[2])
    nt.links.new(mul.outputs[0], nt.nodes["Principled BSDF"].inputs["Base Color"])
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(m)
    # a wall 8 m x 4 m of bays, a floor 8 x 6
    import copy
    wall = []
    for i in range(4):
        for j in range(4):
            src = objs[(i + j) % 2]
            c = src.copy()
            c.data = src.data
            c.location = Vector((-4.0 + 1.0 + i * 2.0, 0.0, 0.5 + j * 1.0))
            bpy.context.scene.collection.objects.link(c)
    fl = [o for o in objs if o.name == "FloorFlag"][0]
    for i in range(4):
        for j in range(3):
            c = fl.copy()
            c.data = fl.data
            c.location = Vector((-3.0 + i * 2.0, -1.0 - 1.0 - j * 2.0, -0.06))
            bpy.context.scene.collection.objects.link(c)
    for o in objs:
        o.hide_render = True
    for n, rot, e, col in (("a", (math.radians(60), 0, math.radians(20)), 3.0, (1.0, 0.75, 0.5)),):
        ld = bpy.data.lights.new(n, 'SUN')
        ld.energy = e
        ld.color = col
        lo = bpy.data.objects.new(n, ld)
        lo.rotation_euler = rot
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, loc, tgt, lens in (("kit_3m", (1.0, -4.0, 1.8), (0.0, 0.0, 1.8), 28), ("kit_floor", (0.0, -9.0, 2.5), (0.0, -3.5, 0.0), 30)):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        cd.lens = lens
        sc.render.resolution_x, sc.render.resolution_y = 1100, 700
        sc.render.filepath = os.path.join(PREVIEW, name + ".png")
        bpy.ops.render.render(write_still=True)


build()
