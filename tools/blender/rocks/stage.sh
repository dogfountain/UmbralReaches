#!/bin/zsh
# One rock-library stage in its own guarded Blender process (tools/blender/run_guarded.sh: 8 GB a run, 12 GB for all
# Blender together, killed under macOS memory pressure). Other agents' work raises the pressure for minutes at a time, so
# this waits (bounded: 10 minutes) for normal pressure before starting and retries a stage the guard killed, at most
# three times. Never raises the guard's limits.
#   tools/blender/rocks/stage.sh <family> <stage> [extra args]     e.g. stage.sh boulders build
cd "$(dirname "$0")/../../.."
fam=$1; st=$2; shift 2
for try in 1 2 3; do
	for i in {1..120}; do
		[ "$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null)" = "1" ] && break
		sleep 5
	done
	tools/blender/run_guarded.sh blender -b -P tools/blender/rocks/rocks.py -- --family "$fam" --stage "$st" "$@"
	rc=$?
	[ $rc -ne 137 ] && exit $rc
	echo "stage.sh: $fam $st killed by the guard (try $try), waiting to retry" >&2
	sleep 20
done
exit 137
