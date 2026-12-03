"""The Wardens' towers' ground work (core/world/realm/wonders/r39/wardens_line.gd), modelled instead of kit boxes.

  tools/blender/run.sh wardens_stone.py -- [--preview DIR]

  art/models/wardens_stone.glb
      Step__hewn          one step of the door stair, placed per step: a dressed tread (nosing chamfered, slightly warped), a solid body 3 m down
                          into the ground, a parapet cheek each side (one block from 3 m down, a coping) 1.0 m over the tread.
                          Frame (the game's): origin at the tread's top, the middle of the step; +x across (the 2.4 m flight, cheeks at +-1.45),
                          +y up, +z along the climb, the step 1.0 long (the game scales z to the tread's length).
      Rubble1..5__hewn    a fallen ashlar: a chamfered block with a fractured face or two, in a unit cube centred on the origin (the game scales it).
Colliders are the kit's, as before: the ramp and the cheek solids are laid by the kit with its visual off.
"""
import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import bmesh
from mathutils import Vector, Matrix, noise
import polish_lib as PL
import r37_west as W

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
PREVIEW = args[args.index("--preview") + 1] if "--preview" in args else ""
P = PL.CP()


def g(x, y, z):
    """the game's local -> Blender."""
    return (x, -z, y)


def stone_col(co):
    t = W.tone_for("stone", co, Vector((0, 0, 0.3)), True)
    v = 0.9 + 0.14 * (W.fbm(co * 2.3 + Vector((3, 1, 2)), 2) - 0.5)
    return (min(t[0] * v, 1.0), min(t[1] * v, 1.0), min(t[2] * v, 1.0), 1.0)


def block(c, size, bevel=0.0, warp=0.0, rnd=None, cleave=0, sub=0):
    """A block at game-local centre c, size (x, y, z) in the game's axes; optional bevel, warp, subdivision and fracture planes."""
    bm = P.of("hewn")
    lay = bm.verts.layers.float_color.get("vc") or bm.verts.layers.float_color.new("vc")
    before = set(bm.verts)
    M = Matrix.Translation(Vector(g(*c))) @ Matrix.Diagonal((size[0], size[2], size[1], 1.0))
    r = bmesh.ops.create_cube(bm, size=1.0, matrix=M)
    if sub:
        bmesh.ops.subdivide_edges(bm, edges=list({e for v in r["verts"] for e in v.link_edges}), cuts=sub, use_grid_fill=True)
    w = min(bevel, min(size) * 0.3)
    if w > 0.004 and not sub:
        bmesh.ops.bevel(bm, geom=list({e for v in r["verts"] for e in v.link_edges}), offset=w, segments=1, affect='EDGES')
    mine = set(bm.verts) - before
    ctr = Vector(g(*c))
    planes = []
    for _ in range(cleave):
        n = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
        planes.append((n, rnd.uniform(0.3, 0.45)))
    for v in mine:
        p = v.co - ctr
        if sub:                                                    # a rounded block: pulled a little toward the ellipsoid
            q = Vector((p.x / size[0], p.y / size[2], p.z / size[1])) * 2.0
            if q.length > 1e-6:
                s = q.normalized().lerp(q, 0.75)
                p = Vector((s.x * size[0], s.y * size[2], s.z * size[1])) * 0.5
        for n, d in planes:                                        # fracture: the corner beyond the plane is cut flat
            sx = Vector((p.x / size[0], p.y / size[2], p.z / size[1]))
            k = sx.dot(n) - d
            if k > 0.0:
                sx -= n * k
                p = Vector((sx.x * size[0], sx.y * size[2], sx.z * size[1]))
        if warp:
            p += Vector((noise.noise(p * 1.9 + Vector((rnd.random() * 9, 0, 0)) if rnd else p), noise.noise(p * 1.9 + Vector((0, 4, 0))), noise.noise(p * 1.9 + Vector((0, 0, 7))))) * warp
        v.co = ctr + p
    bm.normal_update()
    for v in mine:
        v[lay] = stone_col(v.co)


def step_module():
    rnd = random.Random(17)
    # (1 Dec, W66) solid masonry: the body and cheeks are each ONE closed block from 3 m down up to the coping, the full step long, so
    # neighbouring steps abut face to face (no slit between skirts, no gap under the coping, no warped faces to crack apart: the old
    # 0.94-long skirts, the 6.5 cm slot between cheek and coping and the warped cheek blocks showed the void through the flight)
    block((0.0, -0.17, 0.0), (2.4, 0.34, 1.0), 0.04, 0.006, rnd)                  # the tread, its arrises chamfered
    block((0.0, -1.67, 0.0), (2.44, 2.66, 1.0))                                   # the body under it, down into the ground
    for s in (-1.0, 1.0):
        block((s * 1.45, -1.07, 0.0), (0.5, 3.86, 1.0))                           # the cheek, ground to coping (into it 2 cm)
        block((s * 1.45, 0.92, 0.0), (0.64, 0.16, 1.04), 0.04, 0.005, rnd)        # its coping


def build():
    global P
    W.reset()
    P = PL.CP()
    step_module()
    objs = PL.finish(P, "Step", uv_tile={"hewn": 1.9})
    n_step = sum(len(p.vertices) - 2 for p in objs[0].data.polygons)
    # the rubble pieces each their own object
    rub = []
    for i in range(5):
        Q = PL.CP()
        P = Q
        rnd = random.Random(300 + i)
        block((0.0, 0.0, 0.0), (rnd.uniform(0.82, 1.0), rnd.uniform(0.5, 0.8), rnd.uniform(0.7, 0.95)), 0.0, 0.03, rnd, cleave=2 + i % 2, sub=1)
        ob = PL.finish(Q, "Rubble%d" % (i + 1), uv_tile={"hewn": 1.9})
        rub += ob
    allobj = objs + rub
    print("WARDENS stone: step %d tris, rubble %s" % (n_step, [sum(len(p.vertices) - 2 for p in o.data.polygons) for o in rub]))
    W.export(allobj, os.path.join(W.MODELS, "wardens_stone.glb"), "wardens_stone")
    if PREVIEW:
        os.makedirs(PREVIEW, exist_ok=True)
        for k, o in enumerate(objs):
            o.location = Vector((0, 0, 0))
        for i, o in enumerate(rub):
            o.location = Vector((3.0 + i * 1.3, 0.0, 0.5))
        for i in range(4):                                       # a short flight of steps, rising 0.34 a step
            for o in objs:
                c = o.copy()
                c.data = o.data
                c.location = Vector((0, -(i + 1) * 1.0, (i + 1) * 0.34))
                bpy.context.scene.collection.objects.link(c)
        textured_preview(allobj)


def textured_preview(objs):
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 28
    sc.cycles.use_denoising = True
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.1, 0.12, 0.18, 1)
    tex = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "textures")
    m = bpy.data.materials.new("pv")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(os.path.join(tex, "r37_hewn_albedo.png"))
    mul = nt.nodes.new("ShaderNodeMixRGB")
    mul.blend_type = 'MULTIPLY'
    mul.inputs[0].default_value = 1.0
    nt.links.new(img.outputs[0], mul.inputs[1])
    nt.links.new(vc.outputs[0], mul.inputs[2])
    nt.links.new(mul.outputs[0], bsdf.inputs["Base Color"])
    ni = nt.nodes.new("ShaderNodeTexImage")
    ni.image = bpy.data.images.load(os.path.join(tex, "r37_hewn_normal.png"))
    ni.image.colorspace_settings.name = 'Non-Color'
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs[0].default_value = 0.45
    nt.links.new(ni.outputs[0], nm.inputs[1])
    nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])
    for o in bpy.data.objects:
        if o.type == 'MESH':
            o.data.materials.clear()
            o.data.materials.append(m)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, -0.9))
    gnd = bpy.context.active_object
    gm = bpy.data.materials.new("g")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.1, 0.11, 0.07, 1)
    gnd.data.materials.append(gm)
    for n, rot, e, c in (("moon", (math.radians(50), 0, math.radians(215)), 4.0, (0.7, 0.78, 1.0)), ("lamp", (math.radians(75), 0, math.radians(140)), 1.4, (1.0, 0.8, 0.55))):
        ld = bpy.data.lights.new(n, 'SUN')
        ld.energy = e
        ld.color = c
        lo = bpy.data.objects.new(n, ld)
        lo.rotation_euler = rot
        sc.collection.objects.link(lo)
    cd = bpy.data.cameras.new("cam")
    cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam)
    sc.camera = cam
    for name, loc, tgt, lens in (("stair_3m", (3.5, -7.5, 2.2), (0, -2.5, 0.6), 30), ("stair_side", (6.0, -2.0, 1.5), (0, -2.0, 0.4), 30), ("rubble", (7.0, -5.0, 2.2), (6.0, 0.0, 0.4), 32)):
        cam.location = Vector(loc)
        cam.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        cd.lens = lens
        sc.render.resolution_x, sc.render.resolution_y = 1100, 700
        sc.render.filepath = os.path.join(PREVIEW, name + ".png")
        bpy.ops.render.render(write_still=True)


build()
