#!/bin/sh
# Run a Blender build script with the Metal workaround: tools/blender/run.sh boss_bone_abbot.py [-- args]
# Every glTF export: the built colour layer goes out as COLOR_0, and SKINNED meshes are reduced (UMBRAL_REDUCE=10, the default;
# =0 off); static models are exported as authored (1 Dec): tools/blender/reduce_hook.py.
# Skinned bosses: a boss_<name>.py export overwrites the animated GLB; rerun boss_humanoid_anim.py after, then reduce.
export CYCLES_METAL_DISABLE_BINARY_ARCHIVES=1
script="$1"; shift
exec blender -b -P "$(dirname "$0")/reduce_hook.py" -P "$(dirname "$0")/$script" "$@"
