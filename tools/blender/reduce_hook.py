"""Loaded before a build script by tools/blender/run.sh: every bpy.ops.export_scene.gltf in the script first reduces the
meshes it is about to write (reduce_lib.install_export_hook), so a re-export from the original sources keeps the 10x cut.
UMBRAL_REDUCE=<factor> sets it (default 10); UMBRAL_REDUCE=0 turns it off (an original-detail export for a bake)."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import reduce_lib  # noqa: E402

_f = float(os.environ.get("UMBRAL_REDUCE", "10"))
if _f > 1.0:
    reduce_lib.install_export_hook(_f)
    print("REDUCE hook on: factor", _f)
