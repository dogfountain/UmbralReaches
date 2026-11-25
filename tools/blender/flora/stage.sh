#!/bin/zsh
# One flora stage in one Blender process under the memory guard, retried while the guard stops it for the machine's memory
# pressure (other agents' Godot and Blender runs): waits and tries again, up to 12 times. A kill for this run's own size is
# not retried (make the stage lighter).
#   tools/blender/flora/stage.sh flora_tree.py --id oak_0 --stage build
cd "$(dirname "$0")/../../.."
script="$1"; shift
for i in {1..12}; do
	out=$(tools/blender/run_guarded.sh blender -b --python "tools/blender/flora/$script" -- "$@" 2>&1)
	code=$?
	echo "$out" | grep -E "FLORA|Error|rror:|Traceback|line [0-9]+|GUARD"
	if [ $code -ne 137 ]; then exit $code; fi
	if echo "$out" | grep -q "resident"; then exit 137; fi
	sleep 20
done
exit 137
