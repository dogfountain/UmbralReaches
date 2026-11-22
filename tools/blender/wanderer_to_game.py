"""Export the wanderer from its Blender source to the game.

  blender -b art/blender/wanderer.blend -P tools/blender/wanderer_to_game.py
  -> art/models/wanderer_parts.glb   (then: godot --headless --path . --import --quit)

wanderer.blend is the wanderer's source (built once from the game by wanderer_from_game.py). The game
reads one mesh per part from this glb (wanderer_gen.gd mesh()), so only three things matter here:
  - every object that carries a "part" property is a part; linked duplicates share one mesh, written once
  - each part is written in its own space (its bone's frame): object transforms are not baked in
  - material names ARE the game's surface names (cloth, lining, trim, tunic, tunic_trim, leather, sole,
    iron, wood, grip, pants, wrap, strap, staff, cord, glass, orb); the game keeps its own shaders
Moving a part means moving its bone (edit the armature), not the object: the game places parts by the
rig's joints, not by this file.
"""
import bpy, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "art", "models", "wanderer_parts.glb")
SURFACES = {"cloth", "lining", "trim", "tunic", "tunic_trim", "leather", "sole", "iron", "wood", "grip",
            "pants", "wrap", "strap", "staff", "cord", "glass", "orb"}

parts = {}
for ob in bpy.data.objects:
    if ob.type == "MESH" and "part" in ob:
        parts.setdefault(ob["part"], ob.data)
bad = sorted({m.name for me in parts.values() for m in me.materials if m and m.name not in SURFACES})
if bad:
    raise SystemExit("wanderer_to_game: materials the game has no surface for: %s" % ", ".join(bad))

col = bpy.data.collections.new("_export")
bpy.context.scene.collection.children.link(col)
tmp = []
for name, me in sorted(parts.items()):
    ob = bpy.data.objects.new(name, me)        # identity transform: the part's own space
    col.objects.link(ob)
    tmp.append(ob)
for ob in bpy.context.view_layer.objects:
    ob.select_set(ob in tmp)
bpy.ops.export_scene.gltf(
    filepath=OUT, export_format="GLB", use_selection=True, export_yup=True,
    export_normals=True, export_tangents=True, export_texcoords=True,
    export_materials="EXPORT", export_image_format="NONE",
    export_apply=False, export_animations=False, export_skins=False, export_morph=False,
)
for ob in tmp:
    bpy.data.objects.remove(ob)
bpy.data.collections.remove(col)
tris = sum(sum(len(p.vertices) - 2 for p in me.polygons) for me in parts.values())
print("WANDERER TO GAME %s: %d parts, %d tris" % (OUT, len(parts), tris))
