"""Before / after of the GroundedKit.blocks option: the same box list drawn as plain boxes and as the worn block / plank models
(secret_sites.py's ss_block_a/b/c, ss_plank_a/b/c) scaled to each box, on a sample wall, a ruin and a hut.

  tools/blender/run.sh block_compare.py -- --preview DIR      (writes DIR/compare_wall.png, compare_ruin.png, compare_hut.png)
"""
import math
import os
import sys
import random

import bpy
import bmesh
from mathutils import Vector, Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lore_props as LP
import props_stones as ps
import secret_sites as SS

PREVIEW = LP.PREVIEW
V = Vector


def unit_model(kind, i):
    mk = (SS.block if kind == "stone" else SS.plank)(i)[0]
    LP.recalc(mk)
    objs = ps.finish(mk, "U", moss_k=0.0, smooth_sets=(), sharp=60.0)
    return objs[0].data


def boxes_wall():
    out = []
    r = random.Random(3)
    for c in range(3):
        x = -3.0 + (0.45 if c % 2 else 0.0)
        while x < 3.0:
            w = r.uniform(0.7, 1.1)
            out.append(("stone", V((x + w / 2, 0, 0.25 + 0.5 * c)), V((w - 0.02, 0.45, 0.48)), 0.0))
            x += w
    out.append(("stone", V((0, 0, 1.65)), V((6.0, 0.62, 0.22)), 0.0))
    return out


def boxes_ruin():
    out = []
    r = random.Random(5)
    for wall, (cx, cy, al) in enumerate(((0, -2.0, 0), (0, 2.0, 0), (-2.5, 0, 1), (2.5, 0, 1))):
        for i in range(6):
            t = (i + 0.5) / 6 - 0.5
            h = r.uniform(0.6, 2.6) if wall != 3 else r.uniform(0.3, 0.8)
            p = V((cx + (t * 5 if not al else 0), cy + (t * 4 if al else 0), h / 2))
            out.append(("stone", p, V((0.82, 0.5, h) if not al else (0.5, 0.82, h)), 0.0))
    return out


def boxes_hut():
    out = []
    for s in (-1, 1):
        for k in range(7):
            out.append(("wood", V((0, s * 1.5, 0.15 + 0.32 * k)), V((3.2, 0.14, 0.3)), 0.0))
            out.append(("wood", V((s * 1.6, 0, 0.15 + 0.32 * k)), V((0.14, 3.0, 0.3)), 0.0))
    for k in range(5):
        out.append(("wood", V((-1.6 + 0.8 * k, 0, 2.5)), V((0.16, 3.4, 0.2)), 0.0))
    for k in range(3):
        out.append(("wood", V((-1.6 + 0.8 * k * 2, 0, 2.35)), V((0.12, 0.12, 0.5)), 0.0))
    for s in (-1, 1):
        out.append(("stone", V((s * 1.7, s * 1.6, 0.2)), V((0.4, 0.4, 0.4)), 0.0))
    return out


def build(boxes, as_model, x_off):
    mat = bpy.data.materials.new("m")
    mat.use_nodes = True
    mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.5, 0.5, 0.52, 1)
    mat.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.9
    cache = {}
    for n, (kind, c, size, yaw) in enumerate(boxes):
        if as_model:
            key = (kind, hash((round(c.x, 1), round(c.y, 1), round(c.z, 1))) % 3)
            if key not in cache:
                cache[key] = unit_model(*key)
            me = cache[key]
        else:
            me = bpy.data.meshes.new("b")
            bm = bmesh.new()
            bmesh.ops.create_cube(bm, size=1.0)
            bm.to_mesh(me)
            bm.free()
        ob = bpy.data.objects.new("o%d" % n, me)
        bpy.context.scene.collection.objects.link(ob)
        ob.location = c + V((x_off, 0, 0))
        ob.scale = size
        ob.rotation_euler = (0, 0, yaw)
        ob.data.materials.clear()
        ob.data.materials.append(mat)


def render(label, boxes, cam, tgt):
    ps.reset()
    sc = bpy.context.scene
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, -0.01))
    gm = bpy.data.materials.new("g")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.1, 0.12, 0.08, 1)
    bpy.context.active_object.data.materials.append(gm)
    build(boxes, False, -5.0)
    build(boxes, True, 5.0)
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y = 1400, 560
    sc.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.52, 0.58, 1)
    sc.world = w
    sun = bpy.data.lights.new("s", 'SUN')
    sun.energy = 3.0
    so = bpy.data.objects.new("s", sun)
    sc.collection.objects.link(so)
    so.rotation_euler = (math.radians(50), 0, math.radians(140))
    cd = bpy.data.cameras.new("c")
    cd.lens = 30
    co = bpy.data.objects.new("c", cd)
    sc.collection.objects.link(co)
    sc.camera = co
    co.location = cam
    co.rotation_euler = (V(tgt) - cam).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = os.path.join(PREVIEW, "compare_%s.png" % label)
    bpy.ops.render.render(write_still=True)


os.makedirs(PREVIEW, exist_ok=True)
render("wall", boxes_wall(), V((0, -24, 7)), (0, 0, 0.8))
render("ruin", boxes_ruin(), V((0, -26, 11)), (0, 0, 1.2))
render("hut", boxes_hut(), V((0, -22, 9)), (0, 0, 1.3))
