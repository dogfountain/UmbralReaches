#!/bin/zsh
# Run a WINDOWED Godot capture (look-dev stills, review scenes, soaks, perf tours) under the memory guard. Runs go strictly in
# arrival order: each takes a ticket in /tmp/umbral_capture_queue and waits until its ticket is the oldest live one and a window
# is free; then the command runs through tools/blender/run_guarded.sh (which also takes a heavy slot). Dead waiters' tickets and
# a dead owner's window are reclaimed.
#   tools/run_capture.sh godot --path . res://zz/weather_shots.tscn -- --out=<dir> ...
# Never run windowed Godot captures any other way.
# One window at a time (CAPTURE_ALONE=1, the default since 9 Dec: with two open, a covered one stopped drawing and wrote the same still
# for six views, grey). CAPTURE_ALONE=0 allows a second window (Luke, 25 Nov: "if ram stays under 20gb it's fine"; the guard,
# run_guarded.sh, still kills a run on memory pressure), and only when
#   - RAM in use (Activity Monitor's Memory Used: app + wired + compressed) plus one world load's peak (CAPTURE_PEAK_GB, 6.5)
#     stays under CAPTURE_RAM_GB (44),
#   - the other window has finished its world load (open for GUARD_LOAD_S, 300 s): two loads never overlap.
# On 25 Nov two windows plus a bake held memory pressure at warn and the guard killed the loads; the RAM rule is what stops that.
WINDOWS=(/tmp/umbral_capture_lock /tmp/umbral_capture_lock_b)
CAPTURE_RAM_GB=${CAPTURE_RAM_GB:-44}
CAPTURE_PEAK_GB=${CAPTURE_PEAK_GB:-6.5}
GUARD_LOAD_S=${GUARD_LOAD_S:-300}
case "$*" in *perf_tour*|*soak*) CAPTURE_ALONE=1 ;; esac      # (those always run alone, so their frame times are clean)
CAPTURE_ALONE=${CAPTURE_ALONE:-1}
used_gb() {
	vm_stat | awk -v p=$(pagesize) '/Anonymous pages/ {gsub("\\.","",$3); a=$3} /Pages purgeable/ {gsub("\\.","",$3); u=$3}
		/Pages wired down/ {gsub("\\.","",$4); w=$4} /occupied by compressor/ {gsub("\\.","",$5); c=$5}
		END {printf "%.2f", (a - u + w + c) * p / 1073741824}'
}
live() {      # the window is held by a live run
	local owner=$(cat $1/pid 2>/dev/null)
	[ -n "$owner" ] && kill -0 $owner 2>/dev/null
}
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
	for w in $WINDOWS; do
		[ -d $w ] && ! live $w && [ $(( $(date +%s) - $(stat -f %m $w) )) -ge 10 ] && rm -rf $w
	done
	first=$(ls $QUEUE | sort | head -1)
	if [ "$QUEUE/$first" = "$ticket" ]; then
		held=()
		for w in $WINDOWS; do [ -d $w ] && held+=($w); done
		ok=1
		if [ ${#held} -gt 0 ]; then
			[ $CAPTURE_ALONE -eq 1 ] && ok=0
			for h in $held; do
				[ -f $h/alone ] && ok=0
				[ $(( $(date +%s) - $(stat -f %m $h) )) -lt $GUARD_LOAD_S ] && ok=0
			done
			awk -v u=$(used_gb) -v p=$CAPTURE_PEAK_GB -v m=$CAPTURE_RAM_GB 'BEGIN {exit !(u + p > m)}' && ok=0
		fi
		# a headless world test (tools/run_tests.sh, ~5 GB) still LOADING its world: wait (26 Nov: two loads at once and the guard killed
		# the capture); once it is past GUARD_LOAD_S it runs beside us like a second window (1 Dec: the RAM rule above counts it)
		for t in $(pgrep -f -- "--render-thread safe --path"); do
			age=$(ps -o etime= -p $t 2>/dev/null | awk -F'[-:]' '{s=0; for(i=1;i<=NF;i++) s=s*60+$i; print s}')      # (empty: the test ended between pgrep and ps)
			[ -n "$age" ] && [ $age -lt $GUARD_LOAD_S ] && ok=0
		done
		if [ $ok -eq 1 ]; then
			for w in $WINDOWS; do
				if mkdir $w 2>/dev/null; then LOCK=$w; break; fi
			done
		fi
		[ -n "$LOCK" ] && break
	fi
	if [ $announced -eq 0 ]; then
		echo "CAPTURE queued ($(ls $QUEUE | wc -l | tr -d ' ') in line$([ $CAPTURE_ALONE -eq 1 ] && echo ', one window at a time'))" >&2
		announced=1
	fi
	sleep 3
done
echo $$ > $LOCK/pid
[ $CAPTURE_ALONE -eq 1 ] && touch $LOCK/alone
touch $LOCK      # the window's age (load priority, staggered loads) counts from now
rm -f $ticket
trap 'rm -rf $LOCK' EXIT
# Each checkout's captures keep their own world cache (26 Nov: a worktree with other flora and master shared user://realm_cache,
# so each run made the other's cold: ~80 s builds that peaked higher and were killed). An explicit UMBRAL_CACHE_DIR still wins.
export UMBRAL_CACHE_DIR="${UMBRAL_CACHE_DIR-$(pwd -P)/.godot/realm_cache_capture}"
mkdir -p "$UMBRAL_CACHE_DIR"
# The guard runs in the background and a kill of this script is forwarded to it: otherwise the window lock (this script's pid) frees
# after 10 s while the guard and Godot still run, and a second window opens (9 Dec).
GUARD_IS_CAPTURE=1 GUARD_RSS_GB=${GUARD_RSS_GB:-8} "$(dirname $0)/blender/run_guarded.sh" "$@" &
gpid=$!
trap 'kill -TERM $gpid 2>/dev/null; wait $gpid 2>/dev/null; rm -rf $LOCK; exit 143' TERM INT HUP
wait $gpid
exit $?
