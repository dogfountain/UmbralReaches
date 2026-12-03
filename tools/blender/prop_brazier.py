"""The hero brazier (art/models/brazier.glb, DressedProps' model) as a kit prop: art/models/props/prop_brazier.glb, so the kits can
draw it as a MultiMesh (WonderKit.prop_xf / SiteProps.parts need `<part>__<set>` meshes under props/). The same geometry: the bowl,
rim and four legs joined as `prop_brazier__iron`, the plinth as `prop_brazier__stone` (the coals are left out: a kit fire burns in
the bowl), origin at the plinth's foot (the hero model's origin is 0.8 m up it, the rest buried), 1 BU = 1 m, a box collider
`prop_brazier-colonly`. 30 Nov, for the Deep Halls' braziers (the model check's code-built list, item 1).

  tools/blender/run_guarded.sh blender -b -P tools/blender/prop_brazier.py
Runs in a live Blender too (a scene of its own; the other scenes are left alone).
"""
import bpy
import bmesh
import os
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art", "models", "brazier.glb")
OUT = os.path.join(ROOT, "art", "models", "props", "prop_brazier.glb")
SETS = {"iron": ("Bowl", "IronRim", "IronLeg0", "IronLeg1", "IronLeg2", "IronLeg3"), "stone": ("Plinth",)}


def plain(name):
    m = bpy.data.materials.get(name)
    if m is None or m.library is not None:
        m = bpy.data.materials.new(name)
    return m


def build():
    sc = bpy.data.scenes.get("PropBrazier") or bpy.data.scenes.new("PropBrazier")
    if bpy.context.window:
        bpy.context.window.scene = sc
    for o in list(sc.objects):
        bpy.data.objects.remove(o)
    before = set(bpy.data.objects)
    with bpy.context.temp_override(scene=sc):
        bpy.ops.import_scene.gltf(filepath=SRC)
    src = {o.name.split(".")[0]: o for o in bpy.data.objects if o not in before}
    parts = []
    for st, names in SETS.items():
        bm = bmesh.new()
        for n in names:
            o = src[n]
            tmp = o.data.copy()
            tmp.transform(o.matrix_world)
            bm.from_mesh(tmp)
            bpy.data.meshes.remove(tmp)
        parts.append((st, bm))
    zmin = min(v.co.z for _, bm in parts for v in bm.verts)
    objs = []
    for st, bm in parts:
        for v in bm.verts:
            v.co.z -= zmin
        nm = "prop_brazier__" + st
        me = bpy.data.meshes.new(nm)
        bm.to_mesh(me)
        bm.free()
        if me.color_attributes:                     # the built layer as COLOR_0 (unset, the export wrote a white COLOR_0 first)
            me.color_attributes.active_color = me.color_attributes[len(me.color_attributes) - 1]
            me.color_attributes.render_color_index = len(me.color_attributes) - 1
        me.materials.append(plain(st))
        ob = bpy.data.objects.new(nm, me)
        sc.collection.objects.link(ob)
        objs.append(ob)
    pts = [v.co for o in objs for v in o.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    me = bpy.data.meshes.new("prop_brazier-colonly")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector([(lo[i] + hi[i]) * 0.5 + v.co[i] * (hi[i] - lo[i]) for i in range(3)])
    bm.to_mesh(me)
    bm.free()
    col = bpy.data.objects.new("prop_brazier-colonly", me)
    sc.collection.objects.link(col)
    objs.append(col)
    for o in list(src.values()):
        bpy.data.objects.remove(o)
    for o in sc.objects:
        o.select_set(o in objs)
    with bpy.context.temp_override(scene=sc):
        bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', use_selection=True, use_active_scene=True, export_apply=True,
                                  export_yup=True, export_materials='EXPORT', export_image_format='NONE', export_normals=True,
                                  export_texcoords=True)
    tris = sum(len(p.vertices) - 2 for o in objs[:-1] for p in o.data.polygons)
    print("EXPORTED", OUT, "tris", tris, "size %.2f x %.2f x %.2f" % tuple(hi - lo))
    return {"tris": tris, "size": [round(x, 2) for x in hi - lo], "parts": [o.name for o in objs]}


result = build()
