#!/bin/zsh
# Run a WINDOWED Godot capture (look-dev stills, review scenes, soaks, perf tours) under the memory guard, one window at a time
# across every agent (each window takes GPU memory, and GPU memory is what wired the Mac to a halt on 24 Nov). Runs go strictly in
# arrival order: each takes a ticket in /tmp/umbral_capture_queue and waits until its ticket is the oldest live one and the window
# lock is free; then the command runs through tools/blender/run_guarded.sh (which also takes a heavy slot). Dead waiters' tickets
# and a dead owner's lock are reclaimed.
#   tools/run_capture.sh godot --path . res://zz/weather_shots.tscn -- --out=<dir> ...
# Never run windowed Godot captures any other way.
LOCKS=(/tmp/umbral_capture_lock)      # one window: two world loads at once (~6.2 GB each) plus Blender bakes held memory pressure at warn for 10 s+ (25 Nov)
LOCK=""
QUEUE=/tmp/umbral_capture_queue
mkdir -p $QUEUE
ticket=$QUEUE/$(date +%s)_$(printf %08d $$)
echo $$ > $ticket
trap 'rm -f $ticket' EXIT
announced=0
while true; do
	for t in $QUEUE/*(N); do
		owner=$(cat $t 2>/dev/null)
		if [ -n "$owner" ] && ! kill -0 $owner 2>/dev/null; then rm -f $t; fi
	done
	first=$(ls $QUEUE | sort | head -1)
	if [ "$QUEUE/$first" = "$ticket" ]; then
		for l in $LOCKS; do
			owner=$(cat $l/pid 2>/dev/null)
			if [ -n "$owner" ] && ! kill -0 $owner 2>/dev/null; then rm -rf $l; fi
			if mkdir $l 2>/dev/null; then LOCK=$l; break; fi
		done
		[ -n "$LOCK" ] && break
	fi
	if [ $announced -eq 0 ]; then
		echo "CAPTURE queued ($(ls $QUEUE | wc -l | tr -d ' ') in line, one Godot window at a time)" >&2
		announced=1
	fi
	sleep 3
done
echo $$ > $LOCK/pid
rm -f $ticket
trap 'rm -rf $LOCK' EXIT
GUARD_IS_CAPTURE=1 GUARD_RSS_GB=${GUARD_RSS_GB:-8} "$(dirname $0)/blender/run_guarded.sh" "$@"
