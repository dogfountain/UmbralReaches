"""Write (or fix) the Godot .import files of the flora GLBs before Godot imports them (plain python3, no Blender):
    python3 tools/blender/flora/import_flags.py
meshes/generate_lods=false (the leaf cards must never be collapsed by Godot's LOD generator: the models bring LOD0/1/2 and an
impostor of their own) and meshes/light_baking=0 (a lightmap unwrap would overwrite UV2, which carries the wind's sway weight).
"""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
D = os.path.join(ROOT, "art", "models", "flora")

PARAMS = """nodes/root_type=""
nodes/root_name=""
nodes/root_script=null
mesh_library/use_node_names_as_mesh_names=false
array_mesh/deduplicate_surfaces=true
nodes/apply_root_scale=true
nodes/root_scale=1.0
nodes/import_as_skeleton_bones=false
nodes/use_name_suffixes=true
nodes/use_node_type_suffixes=true
meshes/ensure_tangents=true
meshes/generate_lods=false
meshes/create_shadow_meshes=true
meshes/light_baking=0
meshes/lightmap_texel_size=0.2
meshes/force_disable_compression=false
skins/use_named_skins=true
animation/import=false
animation/fps=30
animation/trimming=false
animation/remove_immutable_tracks=true
animation/import_rest_as_RESET=false
import_script/path=""
materials/extract=0
materials/extract_format=0
materials/extract_path=""
_subresources={}
gltf/naming_version=2
gltf/embedded_image_handling=1
gltf/texture_map_mode=1
"""

for f in sorted(os.listdir(D)):
    if not f.endswith(".glb"):
        continue
    p = os.path.join(D, f + ".import")
    if os.path.exists(p):
        s = open(p).read()
        s = re.sub(r"meshes/generate_lods=\w+", "meshes/generate_lods=false", s)
        s = re.sub(r"meshes/light_baking=\d+", "meshes/light_baking=0", s)
        s = re.sub(r"animation/import=\w+", "animation/import=false", s)
        open(p, "w").write(s)
        continue
    open(p, "w").write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="res://art/models/flora/%s"\n\n[params]\n\n%s' % (f, PARAMS))
    print("import flags", f)
