#!/bin/zsh
# Run a WINDOWED Godot capture (look-dev stills, review scenes) under the memory guard, one window at a time across every agent
# (each window takes GPU memory, and GPU memory is what wired the Mac to a halt on 24 Nov). Waits for the capture lock, then runs
# the command through tools/blender/run_guarded.sh (which also takes a heavy slot), and frees the lock when it exits.
#   tools/run_capture.sh godot --path . res://zz/weather_shots.tscn -- --out=<dir> ...
# A lock whose owner died is reclaimed. Never run windowed Godot captures any other way.
LOCK=/tmp/umbral_capture_lock
waited=0
until mkdir $LOCK 2>/dev/null; do
	owner=$(cat $LOCK/pid 2>/dev/null)
	if [ -n "$owner" ] && ! kill -0 $owner 2>/dev/null; then rm -rf $LOCK; continue; fi
	[ $waited -eq 0 ] && echo "CAPTURE waiting for the window lock (one Godot capture at a time)" >&2
	waited=$((waited + 5)); sleep 5
done
echo $$ > $LOCK/pid
trap 'rm -rf $LOCK' EXIT
GUARD_RSS_GB=${GUARD_RSS_GB:-6} "$(dirname $0)/blender/run_guarded.sh" "$@"
