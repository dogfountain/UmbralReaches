"""Loaded before a build script by tools/blender/run.sh: every bpy.ops.export_scene.gltf in the script first makes the built
colour layer COLOR_0 (reduce_lib.fix_colour_slots) and, for SKINNED meshes only, reduces them (reduce_lib.install_export_hook).
Static models (hard surface, architecture, props) are exported as authored since 1 Dec (docs/model_audit_2026-12-01.md).
UMBRAL_REDUCE=<factor> sets the skinned cut (default 10); UMBRAL_REDUCE=0 turns it off."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import reduce_lib  # noqa: E402

_f = float(os.environ.get("UMBRAL_REDUCE", "10"))
reduce_lib.install_export_hook(_f)
print("REDUCE hook on: skinned factor", _f)
